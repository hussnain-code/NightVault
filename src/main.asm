;==============================================================================
; main.asm  -  program entry point of NIGHT VAULT
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
;   1. make the folder that contains "levels\" the working directory, so the
;      game finds its files no matter where the .exe is started from
;   2. seed the random generators, build the sin/cos tables (FPU)
;   3. console launcher  ->  game window  ->  back to the launcher
;
; Modules: main, engine, font, sprites, rng, level, procgen, pathfind,
;          guards, player, world, light, hack, audio, scores, game, ui,
;          launcher, devconsole   (shared header: include\nightvault.inc)
;==============================================================================
INCLUDE nightvault.inc

GetModuleFileNameA      PROTO :DWORD, :PTR BYTE, :DWORD
SetCurrentDirectoryA    PROTO :PTR BYTE
GetFileAttributesA      PROTO :PTR BYTE
SetUnhandledExceptionFilter PROTO :DWORD

INVALID_ATTR    EQU -1
MAX_UP          EQU 4                   ; how many parent folders to try

.data
exePath     BYTE 260 DUP(0)
levelsDir   BYTE "levels",0
parentDir   BYTE "..",0
envLevel    BYTE "NV_LEVEL",0
envState    BYTE "NV_STATE",0
envBuf      BYTE 8 DUP(0)
crashMsg    BYTE 13,10,"NIGHT VAULT crashed - exception ",0
crashAt     BYTE " at address ",0
crashFile   BYTE "crash.log",0
crashText   BYTE "exception XXXXXXXX at XXXXXXXX",13,10
CRASH_LEN   EQU $ - crashText

.code
;------------------------------------------------------------------------------
; FindDataFolder : cd to the exe folder, then up until "levels" exists
;------------------------------------------------------------------------------
FindDataFolder PROC USES ebx edi
    INVOKE GetModuleFileNameA, 0, ADDR exePath, SIZEOF exePath
    test eax, eax
    jz   search
    ; cut the path after the last backslash (scan backwards with STD + SCASB)
    lea  edi, exePath[eax - 1]
    mov  ecx, eax
    mov  al, '\'
    std
    repne scasb
    cld
    jne  search                             ; no backslash found
    mov  BYTE PTR [edi + 1], 0
    INVOKE SetCurrentDirectoryA, ADDR exePath
search:
    mov  ebx, MAX_UP
tryHere:
    INVOKE GetFileAttributesA, ADDR levelsDir
    cmp  eax, INVALID_ATTR
    jne  found
    INVOKE SetCurrentDirectoryA, ADDR parentDir
    dec  ebx
    jnz  tryHere
found:
    ret
FindDataFolder ENDP

;------------------------------------------------------------------------------
; CrashHandler : last-chance exception filter, prints the code and address
;   (stdcall, one parameter = EXCEPTION_POINTERS*). Look the address up in
;   build\NightVault.map to find the procedure.
;------------------------------------------------------------------------------
; HexOut : EAX -> 8 hex digits at EDI (ROL by 4 brings the top nibble down)
HexOut PROC USES ecx
    mov  ecx, 8
nib:
    rol  eax, 4
    mov  edx, eax
    and  edx, 0Fh
    cmp  dl, 10
    jb   @F
    add  dl, 'A' - '0' - 10
@@: add  dl, '0'
    mov  [edi], dl
    inc  edi
    loop nib
    ret
HexOut ENDP

CrashHandler PROC USES ebx edi pInfo:DWORD
    mov  ebx, pInfo
    mov  ebx, [ebx]                         ; -> EXCEPTION_RECORD
    mov  eax, lightRed
    call SetTextColor
    mov  edx, OFFSET crashMsg
    call WriteString
    mov  eax, [ebx]                         ; ExceptionCode
    call WriteHex
    mov  edx, OFFSET crashAt
    call WriteString
    mov  eax, [ebx + 12]                    ; ExceptionAddress
    call WriteHex
    call Crlf
    ; same text into crash.log (works even when stdout is redirected)
    mov  eax, [ebx]
    mov  edi, OFFSET crashText + 10
    call HexOut
    mov  eax, [ebx + 12]
    mov  edi, OFFSET crashText + 22
    call HexOut
    mov  edx, OFFSET crashFile
    call CreateOutputFile
    push eax
    mov  edx, OFFSET crashText
    mov  ecx, CRASH_LEN
    call WriteToFile
    pop  eax
    call CloseFile
    mov  eax, 1                             ; EXCEPTION_EXECUTE_HANDLER
    ret
CrashHandler ENDP

;------------------------------------------------------------------------------
main PROC
    INVOKE SetUnhandledExceptionFilter, OFFSET CrashHandler
    call FindDataFolder
    call Randomize                          ; Irvine32 generator (particles)
    INVOKE GetTickCount
    INVOKE Rng_Seed, eax                    ; our own LCG
    INVOKE Math_Init                        ; FPU sin / cos tables

    ; automated test run (NV_LEVEL / NV_STATE set): skip the launcher
    INVOKE GetEnvironmentVariableA, ADDR envLevel, ADDR envBuf, SIZEOF envBuf
    mov  ebx, eax
    INVOKE GetEnvironmentVariableA, ADDR envState, ADDR envBuf, SIZEOF envBuf
    or   eax, ebx
    jz   launcher
    INVOKE Game_Run
    jmp  quit

launcher:
    INVOKE Launcher_Run
    test eax, eax
    jz   quit
    INVOKE Game_Run
    jmp  launcher
quit:
    INVOKE ExitProcess, 0
main ENDP

END main
