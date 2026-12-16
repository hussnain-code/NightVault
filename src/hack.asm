;==============================================================================
; hack.asm  -  BIT-LOCK : the vault hacking mini-game
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; The vault terminal shows 1..4 eight-bit registers.  Each register holds the
; right key pattern, but rotated.  The player rotates the selected register
; with LEFT / RIGHT (the game literally executes ROL / ROR on the byte) until
; every register matches its key.  A register is correct when
;       current XOR key = 0
; The XOR result is shown too, so you can see which bits are still wrong.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Hack_Start, Hack_Update, Hack_Draw

MAX_ROWS    EQU 4
PANEL_X     EQU 120
PANEL_Y     EQU 60
PANEL_W     EQU 400
PANEL_H     EQU 240

.data
hackN       DWORD 3
hackKey     BYTE MAX_ROWS DUP(0)        ; target patterns
hackCur     BYTE MAX_ROWS DUP(0)        ; what the player rotates
hackSel     DWORD 0
hackTime    DWORD 0
hackTotal   DWORD 0
hackDone    DWORD 0                     ; frames of the "ACCESS GRANTED" flash
hexBuf      BYTE "00h",0
rowLabel    BYTE "R0",0
hexDigits   BYTE "0123456789ABCDEF"

.code
;------------------------------------------------------------------------------
; PopCount : AL = byte -> EAX = number of 1 bits   (SHL + ADC through carry)
;------------------------------------------------------------------------------
PopCount PROC
    xor  edx, edx
    mov  ecx, 8
bitLoop:
    shl  al, 1                              ; top bit -> carry flag
    adc  edx, 0                             ; add the carry
    loop bitLoop
    mov  eax, edx
    ret
PopCount ENDP

;------------------------------------------------------------------------------
; GoodPattern : AL = byte -> EAX = 1 if it has 3..5 bits set and no rotation
;   by 1..7 positions gives the same byte (so there is exactly one answer).
;------------------------------------------------------------------------------
GoodPattern PROC USES ebx
    mov  bl, al
    call PopCount
    cmp  eax, 3
    jb   bad
    cmp  eax, 5
    ja   bad
    mov  al, bl
    mov  ecx, 7
rotLoop:
    rol  al, 1
    cmp  al, bl
    je   bad
    loop rotLoop
    mov  eax, 1
    ret
bad:
    xor  eax, eax
    ret
GoodPattern ENDP

;------------------------------------------------------------------------------
; Hack_Start rows : make a new puzzle
;------------------------------------------------------------------------------
Hack_Start PROC USES ebx esi rows:DWORD
    mov  eax, rows
    mClamp eax, 1, MAX_ROWS
    mov  hackN, eax
    xor  esi, esi
rowLoop:
    INVOKE Rng_Next                         ; random byte from our LCG
    mov  bl, al
    call GoodPattern                        ; (GoodPattern preserves EBX)
    test eax, eax
    jz   rowLoop                            ; try again until it is a good one
    mov  hackKey[esi], bl
    ; scramble: rotate left by 1..7
    INVOKE Rng_Range, 7
    lea  ecx, [eax+1]
    mov  al, bl
    rol  al, cl
    mov  hackCur[esi], al
    inc  esi
    cmp  esi, hackN
    jl   rowLoop

    mov  hackSel, 0
    mov  hackDone, 0
    ; time: 12 s + 6 s per register
    mov  eax, hackN
    imul eax, 6 * FPS
    add  eax, 12 * FPS
    mov  hackTime, eax
    mov  hackTotal, eax
    mLog "Hacking the vault terminal (BIT-LOCK)"
    ret
Hack_Start ENDP

; AllSolved -> EAX = 1 when every register matches (XOR = 0)
AllSolved PROC USES esi
    xor  esi, esi
chk:
    mov  al, hackCur[esi]
    xor  al, hackKey[esi]
    jnz  no
    inc  esi
    cmp  esi, hackN
    jl   chk
    mov  eax, 1
    ret
no:
    xor  eax, eax
    ret
AllSolved ENDP

;------------------------------------------------------------------------------
; Hack_Update -> EAX = 0 running, 1 solved, 2 time out, 3 aborted
;------------------------------------------------------------------------------
Hack_Update PROC USES ebx
    ; success flash running?
    cmp  hackDone, 0
    je   playing
    dec  hackDone
    jnz  running
    mov  eax, 1
    ret
playing:
    INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   @F
    mov  eax, 3
    ret
@@: dec  hackTime
    jnz  @F
    mPlay SFX_FAIL
    mov  eax, 2
    ret
@@:
    ; select register
    INVOKE KeyHit, SC_UP
    mov  ebx, eax
    INVOKE KeyHit, SC_W
    or   eax, ebx
    jz   @F
    cmp  hackSel, 0
    je   @F
    dec  hackSel
    mPlay SFX_MENU
@@: INVOKE KeyHit, SC_DOWN
    mov  ebx, eax
    INVOKE KeyHit, SC_S
    or   eax, ebx
    jz   @F
    mov  eax, hackSel
    inc  eax
    cmp  eax, hackN
    jge  @F
    mov  hackSel, eax
    mPlay SFX_MENU
@@:
    ; rotate the selected register
    mov  ebx, hackSel
    INVOKE KeyHit, SC_LEFT
    push eax
    INVOKE KeyHit, SC_A
    pop  ecx
    or   eax, ecx
    jz   @F
    rol  hackCur[ebx], 1                    ; <-- the actual ROL instruction
    mPlay SFX_TICK
@@: INVOKE KeyHit, SC_RIGHT
    push eax
    INVOKE KeyHit, SC_D
    pop  ecx
    or   eax, ecx
    jz   @F
    ror  hackCur[ebx], 1                    ; <-- the actual ROR instruction
    mPlay SFX_TICK
@@:
IF DEBUG_BUILD
    ; developer cheat for automated tests: F9 solves the lock (REP MOVSB)
    INVOKE KeyHit, SC_F9
    test eax, eax
    jz   @F
    push esi
    push edi
    mov  esi, OFFSET hackKey
    mov  edi, OFFSET hackCur
    mov  ecx, hackN
    cld
    rep  movsb
    pop  edi
    pop  esi
@@:
ENDIF
    INVOKE AllSolved
    test eax, eax
    jz   running
    mov  hackDone, 45
    mPlay SFX_HACKOK
running:
    xor  eax, eax
    ret
Hack_Update ENDP

; HexByte : AL -> hexBuf "XXh"  (SHR 4 = high nibble, AND 0Fh = low nibble)
HexByte PROC USES ebx
    movzx ebx, al
    shr  ebx, 4
    mov  dl, hexDigits[ebx]
    mov  hexBuf[0], dl
    movzx ebx, al
    and  ebx, 0Fh
    mov  dl, hexDigits[ebx]
    mov  hexBuf[1], dl
    ret
HexByte ENDP

;------------------------------------------------------------------------------
; DrawBits value, x, y, size, onColor : 8 boxes, most significant bit first.
;   Bits are tested with BT.
;------------------------------------------------------------------------------
DrawBits PROC USES ebx esi value:DWORD, x:SDWORD, y:SDWORD, sz:DWORD, onColor:DWORD
    mov  esi, 7
bLoop:
    ; x position = x + (7 - bit) * (sz + 2)
    mov  eax, 7
    sub  eax, esi
    mov  ecx, sz
    add  ecx, 2
    imul eax, ecx
    add  eax, x
    mov  ebx, eax
    bt   value, esi
    jnc  zero
    INVOKE FillRect, ebx, y, sz, sz, onColor
    jmp  next
zero:
    INVOKE FillRect, ebx, y, sz, sz, 0FF1A2244h
next:
    dec  esi
    jns  bLoop
    ret
DrawBits ENDP

;------------------------------------------------------------------------------
Hack_Draw PROC USES ebx esi edi
    LOCAL ry:SDWORD, barW:DWORD, diff:DWORD

    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, 0C0000008h
    INVOKE UI_DrawPanel, PANEL_X, PANEL_Y, PANEL_W, PANEL_H
    mText PANEL_X + 14, PANEL_Y + 12, 2 OR TXT_SHADOW, COL_CYAN, "BIT-LOCK"
    mText PANEL_X + 120, PANEL_Y + 17, 1, COL_MUTED, "VAULT TERMINAL  //  SECURITY LAYER"
    mText PANEL_X + 14, PANEL_Y + 34, 1, COL_TEXT, "ROTATE EVERY REGISTER UNTIL IT MATCHES ITS KEY."
    mText PANEL_X + 14, PANEL_Y + 45, 1, COL_DIM, "A REGISTER IS CORRECT WHEN  CURRENT XOR KEY = 0"

    ; time bar
    mov  eax, hackTime
    mov  ecx, PANEL_W - 28
    mul  ecx
    div  hackTotal
    mov  barW, eax
    INVOKE FillRect, PANEL_X + 14, PANEL_Y + 60, PANEL_W - 28, 5, 0FF1A2244h
    mov  ecx, COL_CYAN
    cmp  hackTime, 5 * FPS
    ja   @F
    mov  ecx, COL_RED
@@: INVOKE FillRect, PANEL_X + 14, PANEL_Y + 60, barW, 5, ecx

    mText PANEL_X + 40, PANEL_Y + 74, 1, COL_MUTED, "CURRENT"
    mText PANEL_X + 196, PANEL_Y + 74, 1, COL_MUTED, "KEY"
    mText PANEL_X + 274, PANEL_Y + 74, 1, COL_MUTED, "XOR"

    xor  esi, esi
    mov  ry, PANEL_Y + 88
rowLoop:
    ; highlight of the selected register
    cmp  esi, hackSel
    jne  @F
    INVOKE FillRect, PANEL_X + 8, ry, PANEL_W - 16, 26, 0FF162048h
    INVOKE DrawRect, PANEL_X + 8, ry, PANEL_W - 16, 26, COL_AMBER
@@:
    ; label R0..R3
    mov  eax, esi
    add  al, '0'
    mov  rowLabel[1], al
    mov  eax, ry
    add  eax, 9
    INVOKE DrawText, ADDR rowLabel, PANEL_X + 14, eax, 1, COL_MUTED

    ; current bits (cyan) - green when solved
    movzx eax, hackCur[esi]
    mov  ebx, eax
    xor  bl, hackKey[esi]
    mov  diff, ebx
    mov  ecx, COL_CYAN
    mov  edx, COL_GREEN
    test ebx, ebx
    cmovz ecx, edx                          ; matched -> green
    mov  edx, ry
    add  edx, 5
    INVOKE DrawBits, eax, PANEL_X + 40, edx, 14, ecx
    ; key bits (small, gold)
    movzx eax, hackKey[esi]
    mov  edx, ry
    add  edx, 8
    INVOKE DrawBits, eax, PANEL_X + 196, edx, 8, COL_GOLD
    ; xor bits (red = wrong bit)
    mov  edx, ry
    add  edx, 8
    INVOKE DrawBits, diff, PANEL_X + 274, edx, 8, COL_RED
    ; hex value of the current register
    mov  al, hackCur[esi]
    call HexByte
    mov  eax, ry
    add  eax, 9
    INVOKE DrawText, ADDR hexBuf, PANEL_X + 364, eax, 1, COL_TEXT

    add  ry, 32
    inc  esi
    cmp  esi, hackN
    jl   rowLoop

    cmp  hackDone, 0
    je   @F
    INVOKE FillRect, PANEL_X + 60, PANEL_Y + 100, PANEL_W - 120, 40, 0F0081A10h
    INVOKE DrawRect, PANEL_X + 60, PANEL_Y + 100, PANEL_W - 120, 40, COL_GREEN
    mTextC PANEL_Y + 113, 2 OR TXT_SHADOW, COL_GREEN, "ACCESS GRANTED"
@@:
    mText PANEL_X + 14, PANEL_Y + PANEL_H - 16, 1, COL_MUTED, "{ } ROL / ROR     ^ | SELECT     ESC ABORT"
    ret
Hack_Draw ENDP

END
