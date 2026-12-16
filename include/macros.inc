;==============================================================================
; macros.inc  -  NIGHT VAULT macros (MACRO / ENDM)
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;==============================================================================

;------------------------------------------------------------------------------
; mTileIndex dst, tx, ty
;   dst = ty * MAP_W + tx   (MAP_W = 40 = 5 * 8)
;   Uses LEA with scaled-index addressing instead of a slow MUL.
;   dst must be a register different from tx / ty.
;------------------------------------------------------------------------------
mTileIndex MACRO dst, tx, ty
    mov  dst, ty
    lea  dst, [dst + dst*4]         ; dst = ty * 5
    lea  dst, [dst*8]               ; dst = ty * 40
    add  dst, tx
ENDM

;------------------------------------------------------------------------------
; mClamp reg, lo, hi   -  keep a signed register inside [lo, hi] using CMOVcc
;   (reg must not be EDX)
;------------------------------------------------------------------------------
mClamp MACRO reg, lo, hi
    push edx
    mov  edx, lo
    cmp  reg, edx
    cmovl reg, edx                  ; if reg < lo  then reg = lo
    mov  edx, hi
    cmp  reg, edx
    cmovg reg, edx                  ; if reg > hi  then reg = hi
    pop  edx
ENDM

;------------------------------------------------------------------------------
; mAbs reg  -  absolute value of a signed register
;------------------------------------------------------------------------------
mAbs MACRO reg
    LOCAL done
    test reg, reg
    jns  done
    neg  reg
done:
ENDM

;------------------------------------------------------------------------------
; mText x, y, scale, color, "string"
;   Puts the string literal into .data and draws it - keeps UI code short.
;------------------------------------------------------------------------------
mText MACRO x, y, scale, color, text:VARARG
    LOCAL s
    .data
    s BYTE text, 0
    .code
    INVOKE DrawText, ADDR s, x, y, scale, color
ENDM

; mTextC y, scale, color, "string"   - horizontally centred text
mTextC MACRO y, scale, color, text:VARARG
    LOCAL s
    .data
    s BYTE text, 0
    .code
    INVOKE DrawTextC, ADDR s, y, scale, color
ENDM

; mToast color, "string"  - pop-up message during gameplay
mToast MACRO color, text:VARARG
    LOCAL s
    .data
    s BYTE text, 0
    .code
    INVOKE World_Toast, ADDR s, color
ENDM

; mLog "string"  - write a line to the developer console
mLog MACRO text:VARARG
    LOCAL s
    .data
    s BYTE text, 0
    .code
    INVOKE Dev_Log, ADDR s
ENDM

;------------------------------------------------------------------------------
; mPlay id  -  play a sound effect (assembles to nothing in a silent build)
;------------------------------------------------------------------------------
mPlay MACRO id
    IF ENABLE_SOUND
        INVOKE Audio_Play, id
    ENDIF
ENDM

;------------------------------------------------------------------------------
; mKeyHeld scancode -> EAX = non-zero while the key is held down
;------------------------------------------------------------------------------
mKeyHeld MACRO sc
    mov  eax, keyState
    movzx eax, BYTE PTR [eax + sc]
ENDM
