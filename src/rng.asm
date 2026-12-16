;==============================================================================
; rng.asm  -  random numbers, FPU math and string helpers
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
;  * Our own Linear Congruential Generator (LCG):
;        seed = seed * 1103515245 + 12345      (mod 2^32)
;        result = (seed >> 16) AND 7FFFh
;    (Irvine's Randomize / RandomRange are also used elsewhere.)
;  * FPU helpers: distance (FSQRT), angle (FPATAN), sin/cos tables (FSINCOS)
;  * integer -> text conversion with DIV and the stack
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Rng_Seed, Rng_Next, Rng_Range, Math_Init, Math_Dist, Math_Angle
PUBLIC Math_AngleDiff, IntToStr, TimeToStr, StrCopy, StrCat

LCG_A   EQU 1103515245
LCG_C   EQU 12345

.data
rngSeed     DWORD 12345678h
degToRad    REAL4 0.0174532925
radToDeg    REAL4 57.2957795
sinTab      REAL4 360 DUP(0.0)
cosTab      REAL4 360 DUP(0.0)

.code
;------------------------------------------------------------------------------
Rng_Seed PROC seed:DWORD
    mov  eax, seed
    mov  rngSeed, eax
    ret
Rng_Seed ENDP

; Rng_Next -> EAX = 0..32767
Rng_Next PROC
    mov  eax, rngSeed
    mov  ecx, LCG_A
    mul  ecx                                ; EDX:EAX = seed * A (keep low 32 bits)
    add  eax, LCG_C
    mov  rngSeed, eax
    shr  eax, 16
    and  eax, 7FFFh
    ret
Rng_Next ENDP

; Rng_Range n -> EAX = 0 .. n-1   (remainder of a DIV)
Rng_Range PROC n:DWORD
    mov  ecx, n
    jecxz zero                              ; avoid divide by zero
    INVOKE Rng_Next
    xor  edx, edx
    div  n
    mov  eax, edx
    ret
zero:
    xor  eax, eax
    ret
Rng_Range ENDP

;------------------------------------------------------------------------------
; Math_Init : sin / cos lookup tables, one entry per degree (FSINCOS)
;------------------------------------------------------------------------------
Math_Init PROC USES esi
    LOCAL deg:DWORD
    mov  deg, 0
    xor  esi, esi
tabLoop:
    fild deg                                ; ST0 = degrees
    fmul degToRad                           ; ST0 = radians
    fsincos                                 ; ST0 = cos, ST1 = sin
    fstp cosTab[esi*4]
    fstp sinTab[esi*4]
    inc  esi
    inc  deg
    cmp  esi, 360
    jl   tabLoop
    ret
Math_Init ENDP

;------------------------------------------------------------------------------
; Math_Dist dx, dy -> EAX = round( sqrt(dx*dx + dy*dy) )
;------------------------------------------------------------------------------
Math_Dist PROC dx1:SDWORD, dy1:SDWORD
    LOCAL res:SDWORD
    fild dx1
    fmul st(0), st(0)                       ; dx^2
    fild dy1
    fmul st(0), st(0)                       ; dy^2
    fadd                                    ; dx^2 + dy^2
    fsqrt
    fistp res
    mov  eax, res
    ret
Math_Dist ENDP

;------------------------------------------------------------------------------
; Math_Angle dx, dy -> EAX = direction in degrees 0..359  (0 = right, 90 = down)
;   FPATAN computes atan(ST1 / ST0) with the correct quadrant.
;------------------------------------------------------------------------------
Math_Angle PROC dx1:SDWORD, dy1:SDWORD
    LOCAL res:SDWORD
    fild dy1                                ; ST0 = dy
    fild dx1                                ; ST0 = dx, ST1 = dy
    fpatan                                  ; ST0 = atan2(dy, dx) radians
    fmul radToDeg
    fistp res
    mov  eax, res
    cmp  eax, 0
    jge  @F
    add  eax, 360
@@: cmp  eax, 360
    jl   @F
    sub  eax, 360
@@: ret
Math_Angle ENDP

;------------------------------------------------------------------------------
; Math_AngleDiff a, b -> EAX = shortest signed turn from a to b (-180..180)
;------------------------------------------------------------------------------
Math_AngleDiff PROC a:SDWORD, b:SDWORD
    mov  eax, b
    sub  eax, a
wrapHi:
    cmp  eax, 180
    jle  wrapLo
    sub  eax, 360
    jmp  wrapHi
wrapLo:
    cmp  eax, -180
    jge  done
    add  eax, 360
    jmp  wrapLo
done:
    ret
Math_AngleDiff ENDP

;------------------------------------------------------------------------------
; IntToStr value, buf -> EAX = length.  Digits are produced backwards by DIV,
; pushed on the stack, then popped in the right order.
;------------------------------------------------------------------------------
IntToStr PROC USES ebx edi value:SDWORD, buf:PTR BYTE
    mov  edi, buf
    mov  eax, value
    xor  ebx, ebx                           ; digit count
    test eax, eax
    jns  positive
    mov  BYTE PTR [edi], '-'
    inc  edi
    neg  eax
positive:
    mov  ecx, 10
divLoop:
    xor  edx, edx
    div  ecx                                ; EAX = quotient, EDX = digit
    push edx
    inc  ebx
    test eax, eax
    jnz  divLoop
    mov  ecx, ebx
popLoop:
    pop  eax
    add  al, '0'
    mov  [edi], al
    inc  edi
    loop popLoop
    mov  BYTE PTR [edi], 0
    mov  eax, edi
    sub  eax, buf                           ; length
    ret
IntToStr ENDP

;------------------------------------------------------------------------------
; TimeToStr frames, buf : "MM:SS"   (60 frames = 1 second)
;------------------------------------------------------------------------------
TimeToStr PROC USES edi frames:DWORD, buf:PTR BYTE
    mov  edi, buf
    mov  eax, frames
    xor  edx, edx
    mov  ecx, FPS
    div  ecx                                ; EAX = seconds
    xor  edx, edx
    mov  ecx, 60
    div  ecx                                ; EAX = minutes, EDX = seconds
    push edx
    cmp  eax, 99
    jbe  @F
    mov  eax, 99
@@: xor  edx, edx
    mov  ecx, 10
    div  ecx
    add  al, '0'
    add  dl, '0'
    mov  [edi], al
    mov  [edi+1], dl
    mov  BYTE PTR [edi+2], ':'
    pop  eax
    xor  edx, edx
    div  ecx
    add  al, '0'
    add  dl, '0'
    mov  [edi+3], al
    mov  [edi+4], dl
    mov  BYTE PTR [edi+5], 0
    ret
TimeToStr ENDP

;------------------------------------------------------------------------------
; StrCopy dst, src  -  REP MOVSB (length + 1 for the terminating zero)
;------------------------------------------------------------------------------
StrCopy PROC USES esi edi dst:PTR BYTE, src:PTR BYTE
    INVOKE Str_length, src
    mov  ecx, eax
    inc  ecx
    mov  esi, src
    mov  edi, dst
    cld
    rep  movsb
    ret
StrCopy ENDP

;------------------------------------------------------------------------------
; StrCat dst, src  -  REPNE SCASB finds the end of dst, then copy src there
;------------------------------------------------------------------------------
StrCat PROC USES edi dst:PTR BYTE, src:PTR BYTE
    mov  edi, dst
    xor  eax, eax
    mov  ecx, -1
    cld
    repne scasb                             ; stop after the 0 byte
    dec  edi                                ; back onto the 0
    INVOKE StrCopy, edi, src
    ret
StrCat ENDP

END
