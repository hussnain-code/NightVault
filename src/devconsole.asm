;==============================================================================
; devconsole.asm  -  live developer console next to the game window
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; While the SDL window runs the game, the text console shows engine
; statistics (FPS, state, guard AI states, BFS calls ...) at fixed places
; with SetConsoleCursorPosition, plus a scrolling event log kept in a ring
; buffer (2-D array of strings, copied with REP MOVSB).
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Dev_Init, Dev_Update, Dev_Log

LOG_LINES   EQU 10
LOG_W       EQU 64
STATE_W     EQU 12                      ; row width of the state name tables
LOG_TOP     EQU 14                      ; first console row of the log

; console colours (foreground + background * 16)
C_TITLE     EQU black + (cyan * 16)
C_LABEL     EQU cyan
C_VALUE     EQU white
C_GOOD      EQU lightGreen
C_WARN      EQU yellow
C_BAD       EQU lightRed

.data
hOut        DWORD 0
devActive   DWORD 0
startTick   DWORD 0
cpos        COORD <0, 0>
cursorInfo  CONSOLE_CURSOR_INFO <1, 0>

logBuf      BYTE LOG_LINES * LOG_W DUP(0)   ; ring buffer of log lines
logHead     DWORD 0                         ; next line to write
logCount    DWORD 0
tmpLine     BYTE LOG_W DUP(0)
numStr      BYTE 16 DUP(0)
blanks      BYTE 16 DUP(' '), 0

stateNames  BYTE "TITLE",0,6 DUP(0)
            BYTE "MENU",0,7 DUP(0)
            BYTE "LEVELSELECT",0
            BYTE "BRIEFING",0,3 DUP(0)
            BYTE "PLAYING",0,4 DUP(0)
            BYTE "PAUSED",0,5 DUP(0)
            BYTE "HACKING",0,4 DUP(0)
            BYTE "BUSTED",0,5 DUP(0)
            BYTE "COMPLETE",0,3 DUP(0)
            BYTE "NAME ENTRY",0,1 DUP(0)
            BYTE "SCORES",0,5 DUP(0)
            BYTE "HELP",0,7 DUP(0)
            BYTE "QUIT",0,7 DUP(0)
guardNames  BYTE "PATROL",0,5 DUP(0)
            BYTE "WAIT",0,7 DUP(0)
            BYTE "SUSPICIOUS",0,1 DUP(0)
            BYTE "INVESTIGATE",0
            BYTE "ALERT",0,6 DUP(0)
            BYTE "SEARCH",0,5 DUP(0)
guardColors DWORD C_GOOD, C_GOOD, C_WARN, C_WARN, C_BAD, C_WARN

sTitle      BYTE " NIGHT VAULT  //  DEVELOPER CONSOLE                         x86 MASM + SDL2 ",0
sHint       BYTE " The game runs in the other window. Close it (or QUIT) to return here.",0
sFps        BYTE "FPS",0
sFrame      BYTE "FRAME",0
sState      BYTE "STATE",0
sLevel      BYTE "LEVEL",0
sTime       BYTE "TIME",0
sPlayer     BYTE "PLAYER",0
sLoot       BYTE "LOOT",0
sAlert      BYTE "ALERT",0
sAlarm      BYTE "ALARM",0
sBfs        BYTE "BFS RUNS",0
sUptime     BYTE "UPTIME ms",0
sGuards     BYTE "GUARD AI",0
sLog        BYTE "EVENT LOG",0
sComma      BYTE ",",0
sOff        BYTE "OFF ",0
sG          BYTE "G",0
sColon      BYTE ": ",0
sHidden     BYTE "HIDDEN ",0
sVisible    BYTE "VISIBLE",0

.code
;------------------------------------------------------------------------------
; At col, row : move the console cursor (packs X / Y into the COORD struct)
;------------------------------------------------------------------------------
At PROC col:DWORD, row:DWORD
    mov  eax, col
    mov  cpos.X, ax
    mov  eax, row
    mov  cpos.Y, ax
    INVOKE SetConsoleCursorPosition, hOut, cpos
    ret
At ENDP

; Print col, row, text, color
Print PROC col:DWORD, row:DWORD, pText:PTR BYTE, clr:DWORD
    INVOKE At, col, row
    mov  eax, clr
    call SetTextColor
    mov  edx, pText
    call WriteString
    ret
Print ENDP

; PrintNum col, row, value, color  (pads with blanks to erase old digits)
PrintNum PROC col:DWORD, row:DWORD, v:SDWORD, clr:DWORD
    INVOKE IntToStr, v, ADDR numStr
    INVOKE Print, col, row, ADDR numStr, clr
    mov  edx, OFFSET blanks + 10            ; 6 blanks
    call WriteString
    ret
PrintNum ENDP

;------------------------------------------------------------------------------
; Dev_Init : clear the console and draw the static frame
;------------------------------------------------------------------------------
Dev_Init PROC USES ebx
    INVOKE GetStdHandle, STD_OUTPUT_HANDLE
    mov  hOut, eax
    INVOKE SetConsoleCursorInfo, hOut, ADDR cursorInfo   ; hide the cursor
    INVOKE GetTickCount
    mov  startTick, eax
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE Print, 0, 0, ADDR sTitle, C_TITLE
    INVOKE Print, 0, 1, ADDR sHint, gray
    INVOKE Print, 2, 3, ADDR sFps, C_LABEL
    INVOKE Print, 2, 4, ADDR sFrame, C_LABEL
    INVOKE Print, 2, 5, ADDR sState, C_LABEL
    INVOKE Print, 2, 6, ADDR sLevel, C_LABEL
    INVOKE Print, 2, 7, ADDR sTime, C_LABEL
    INVOKE Print, 2, 8, ADDR sPlayer, C_LABEL
    INVOKE Print, 2, 9, ADDR sLoot, C_LABEL
    INVOKE Print, 2, 10, ADDR sAlert, C_LABEL
    INVOKE Print, 2, 11, ADDR sAlarm, C_LABEL
    INVOKE Print, 26, 3, ADDR sBfs, C_LABEL
    INVOKE Print, 26, 4, ADDR sUptime, C_LABEL
    INVOKE Print, 48, 3, ADDR sGuards, C_LABEL
    INVOKE Print, 2, LOG_TOP - 1, ADDR sLog, C_LABEL
    mov  devActive, 1
    call DrawLog
    ret
Dev_Init ENDP

;------------------------------------------------------------------------------
; Dev_Update : refresh the numbers (called twice per second)
;------------------------------------------------------------------------------
Dev_Update PROC USES ebx esi edi
    cmp  devActive, 0
    je   done
    mov  ebx, C_GOOD
    mov  eax, C_WARN
    cmp  fpsValue, 50
    cmovb ebx, eax                          ; yellow when the game is slow
    INVOKE PrintNum, 12, 3, fpsValue, ebx
    INVOKE PrintNum, 12, 4, frameCount, C_VALUE
    ; state name from the 2-D table
    mov  eax, gameState
    imul eax, STATE_W
    lea  esi, stateNames[eax]
    INVOKE Print, 12, 5, esi, lightCyan
    mov  edx, OFFSET blanks + 4
    call WriteString
    INVOKE PrintNum, 12, 6, currentLevel, C_VALUE
    INVOKE TimeToStr, levelFrames, ADDR numStr
    INVOKE Print, 12, 7, ADDR numStr, C_VALUE
    ; player tile x , y  (tile = pixel SHR 4)
    mov  eax, plX
    sar  eax, TILE_SHIFT
    INVOKE PrintNum, 12, 8, eax, C_VALUE
    mov  eax, plY
    sar  eax, TILE_SHIFT
    INVOKE PrintNum, 16, 8, eax, C_VALUE
    mov  esi, OFFSET sVisible
    cmp  plHidden, 0
    je   @F
    mov  esi, OFFSET sHidden
@@: INVOKE Print, 20, 8, esi, C_LABEL
    INVOKE PrintNum, 12, 9, plLoot, yellow
    mov  ebx, C_GOOD
    mov  eax, C_BAD
    cmp  alertMeter, 50
    cmovae ebx, eax
    INVOKE PrintNum, 12, 10, alertMeter, ebx
    cmp  alarmTimer, 0
    jne  @F
    INVOKE Print, 12, 11, ADDR sOff, C_GOOD
    jmp  alarmDone
@@: INVOKE PrintNum, 12, 11, alarmTimer, C_BAD
alarmDone:
    INVOKE PrintNum, 38, 3, bfsCalls, C_VALUE
    INVOKE GetTickCount
    sub  eax, startTick
    INVOKE PrintNum, 38, 4, eax, C_VALUE

    ; ---- guard AI states ----
    xor  ebx, ebx
    mov  esi, OFFSET guards
guardLoop:
    cmp  ebx, MAX_GUARDS
    jae  guardsDone
    lea  edi, [ebx + 4]                     ; console row
    cmp  ebx, guardCount
    jb   live
    INVOKE Print, 48, edi, ADDR blanks, C_LABEL
    jmp  nextGuard
live:
    INVOKE Print, 48, edi, ADDR sG, C_LABEL
    lea  eax, [ebx + 1]
    call WriteDec
    mov  edx, OFFSET sColon
    call WriteString
    ASSUME esi:PTR GUARD
    mov  eax, [esi].state
    ASSUME esi:NOTHING
    mov  ecx, guardColors[eax*4]
    imul eax, STATE_W
    lea  edx, guardNames[eax]
    INVOKE Print, 53, edi, edx, ecx
    mov  edx, OFFSET blanks + 4
    call WriteString
nextGuard:
    add  esi, SIZEOF GUARD
    inc  ebx
    jmp  guardLoop
guardsDone:
    call DrawLog
    mov  eax, lightGray
    call SetTextColor
done:
    ret
Dev_Update ENDP

;------------------------------------------------------------------------------
; DrawLog : print the ring buffer, oldest line first
;------------------------------------------------------------------------------
DrawLog PROC USES ebx esi edi
    cmp  devActive, 0
    je   done
    xor  ebx, ebx                           ; screen line
lineLoop:
    cmp  ebx, LOG_LINES
    jae  done
    ; ring index = (head - count + line) mod LOG_LINES
    mov  eax, logHead
    sub  eax, logCount
    add  eax, ebx
    add  eax, LOG_LINES
    xor  edx, edx
    mov  ecx, LOG_LINES
    div  ecx
    imul edx, LOG_W
    lea  esi, logBuf[edx]
    lea  edi, [ebx + LOG_TOP]
    mov  ecx, gray
    cmp  ebx, logCount
    jae  @F
    mov  ecx, lightGray
    lea  eax, [ebx + 1]
    cmp  eax, logCount
    jne  @F
    mov  ecx, white                         ; newest line is bright
@@: INVOKE Print, 2, edi, esi, ecx
    ; erase the rest of the row
    INVOKE Str_length, esi
    mov  ecx, LOG_W
    sub  ecx, eax
    jle  nextLine
padLoop:
    push ecx
    mov  al, ' '
    call WriteChar
    pop  ecx
    loop padLoop
nextLine:
    inc  ebx
    jmp  lineLoop
done:
    ret
DrawLog ENDP

;------------------------------------------------------------------------------
; Dev_Log text : add a line "[mm:ss] text" to the ring buffer
;------------------------------------------------------------------------------
Dev_Log PROC USES ebx esi edi pText:PTR BYTE
    ; timestamp from GetTickCount
    INVOKE GetTickCount
    sub  eax, startTick
    xor  edx, edx
    mov  ecx, 1000 / FPS + 1                ; ms -> frames (approx.)
    div  ecx
    INVOKE TimeToStr, eax, ADDR numStr
    mov  tmpLine, '['
    INVOKE StrCopy, ADDR tmpLine + 1, ADDR numStr
    INVOKE Str_length, ADDR tmpLine
    mov  WORD PTR tmpLine[eax], ' ]'        ; "] " (little endian)
    mov  tmpLine[eax + 2], 0

    ; destination row in the ring buffer
    mov  eax, logHead
    imul eax, LOG_W
    lea  edi, logBuf[eax]
    INVOKE Str_length, ADDR tmpLine
    mov  ecx, eax
    mov  esi, OFFSET tmpLine
    cld
    rep  movsb                              ; copy the time stamp
    mov  ebx, LOG_W - 1
    sub  ebx, eax                           ; room left in the row
    INVOKE Str_length, pText
    cmp  eax, ebx
    cmova eax, ebx                          ; clip long messages
    mov  ecx, eax
    mov  esi, pText
    rep  movsb                              ; copy the message
    mov  BYTE PTR [edi], 0

    inc  logHead
    cmp  logHead, LOG_LINES
    jb   @F
    mov  logHead, 0
@@: cmp  logCount, LOG_LINES
    jae  @F
    inc  logCount
@@: call DrawLog
    ret
Dev_Log ENDP

END
