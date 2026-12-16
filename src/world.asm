;==============================================================================
; world.asm  -  everything in the level that is not the player or a guard:
;               lasers, alarm, pickups on the floor, particles, noise rings,
;               the thrown noise-maker can and pop-up messages ("toasts")
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;==============================================================================
INCLUDE nightvault.inc

PUBLIC World_Reset, World_Update, World_DrawItems, World_DrawLasers
PUBLIC World_DrawEffects, World_Toast, World_Particles, World_AddRing
PUBLIC World_TriggerAlarm, World_ThrowCan, World_OpenVault

ALARM_FRAMES    EQU 600                 ; alarm lasts 10 seconds
TOAST_FRAMES    EQU 150
RING_POINTS     EQU 36
GRAVITY         EQU 14                  ; 8.8 fixed point

.data
alarmTimer  DWORD 0
alarmCount  DWORD 0
laserActive DWORD 1
laserTimer  DWORD 0
shakeTimer  DWORD 0

particles   PARTICLE MAX_PARTICLES DUP(<>)
rings       RING MAX_RINGS DUP(<>)
ringPts     SDL_Point RING_POINTS DUP(<>)

toastText   BYTE 64 DUP(0)
toastColor  DWORD COL_TEXT
toastTimer  DWORD 0

; the flying noise-maker can
canActive   DWORD 0
canFromX    SDWORD 0
canFromY    SDWORD 0
canToX      SDWORD 0
canToY      SDWORD 0
canT        DWORD 0
canDur      DWORD 0

msgAlarm    BYTE "ALARM! EVERY GUARD IS COMING!",0
logAlarm    BYTE "ALARM triggered - all guards alerted",0
msgVault    BYTE "VAULT DOOR OPEN",0

.code
;------------------------------------------------------------------------------
World_Reset PROC USES edi
    cld
    xor  eax, eax
    mov  edi, OFFSET particles
    mov  ecx, SIZEOF particles
    rep  stosb
    mov  edi, OFFSET rings
    mov  ecx, SIZEOF rings
    rep  stosb
    mov  alarmTimer, eax
    mov  alarmCount, eax
    mov  shakeTimer, eax
    mov  toastTimer, eax
    mov  canActive, eax
    mov  viewOX, eax
    mov  viewOY, eax
    mov  laserActive, 1
    mov  eax, laserOnT
    mov  laserTimer, eax
    ret
World_Reset ENDP

;------------------------------------------------------------------------------
; World_Toast text, color : show a message at the bottom of the map
;------------------------------------------------------------------------------
World_Toast PROC pText:PTR BYTE, color:DWORD
    INVOKE StrCopy, ADDR toastText, pText
    mov  eax, color
    mov  toastColor, eax
    mov  toastTimer, TOAST_FRAMES
    ret
World_Toast ENDP

;------------------------------------------------------------------------------
; World_Particles x, y, color, count : burst of sparks (map pixels).
;   Velocities come from Irvine32's RandomRange.
;------------------------------------------------------------------------------
World_Particles PROC USES ebx esi x:SDWORD, y:SDWORD, color:DWORD, count:DWORD
    mov  esi, OFFSET particles
    mov  ebx, MAX_PARTICLES
findFree:
    test ebx, ebx
    jz   done
    cmp  count, 0
    je   done
    ASSUME esi:PTR PARTICLE
    cmp  [esi].life, 0
    jne  next
    mov  eax, x
    shl  eax, 8
    mov  [esi].x, eax
    mov  eax, y
    shl  eax, 8
    mov  [esi].y, eax
    mov  eax, 600
    call RandomRange                        ; Irvine32: EAX = 0 .. 599
    sub  eax, 300
    mov  [esi].vx, eax
    mov  eax, 500
    call RandomRange
    sub  eax, 420
    mov  [esi].vy, eax
    mov  eax, 25
    call RandomRange
    add  eax, 20
    mov  [esi].life, eax
    mov  eax, color
    mov  [esi].color, eax
    dec  count
next:
    ASSUME esi:NOTHING
    add  esi, SIZEOF PARTICLE
    dec  ebx
    jmp  findFree
done:
    ret
World_Particles ENDP

;------------------------------------------------------------------------------
World_AddRing PROC USES esi x:SDWORD, y:SDWORD, maxR:DWORD, color:DWORD
    mov  esi, OFFSET rings
    mov  ecx, MAX_RINGS
findRing:
    ASSUME esi:PTR RING
    cmp  [esi].maxR, 0
    je   use
    add  esi, SIZEOF RING
    loop findRing
    mov  esi, OFFSET rings                  ; all busy: reuse the first
use:
    mov  eax, x
    mov  [esi].x, eax
    mov  eax, y
    mov  [esi].y, eax
    mov  [esi].r, 2
    mov  eax, maxR
    mov  [esi].maxR, eax
    mov  eax, color
    mov  [esi].color, eax
    ASSUME esi:NOTHING
    ret
World_AddRing ENDP

;------------------------------------------------------------------------------
; World_TriggerAlarm tile : sirens, red lights, every guard runs to the tile
;------------------------------------------------------------------------------
World_TriggerAlarm PROC tileIdx:DWORD
    cmp  alarmTimer, ALARM_FRAMES - 60      ; re-triggered within 1 s? ignore
    ja   done
    cmp  alarmTimer, 0
    jne  refresh
    inc  alarmCount
    INVOKE World_Toast, ADDR msgAlarm, COL_RED
    INVOKE Dev_Log, ADDR logAlarm
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 1
    ENDIF
refresh:
    mov  alarmTimer, ALARM_FRAMES
    mov  shakeTimer, 24
    INVOKE Guards_Alert, tileIdx
done:
    ret
World_TriggerAlarm ENDP

;------------------------------------------------------------------------------
; World_ThrowCan fromX, fromY, toX, toY (map pixels)
;------------------------------------------------------------------------------
World_ThrowCan PROC fx:SDWORD, fy:SDWORD, tx:SDWORD, ty:SDWORD
    mov  eax, fx
    mov  canFromX, eax
    mov  eax, fy
    mov  canFromY, eax
    mov  eax, tx
    mov  canToX, eax
    mov  eax, ty
    mov  canToY, eax
    mov  eax, tx
    sub  eax, fx
    mov  ecx, ty
    sub  ecx, fy
    INVOKE Math_Dist, eax, ecx
    shr  eax, 2                             ; flight time ~ distance / 4
    mClamp eax, 10, 40
    mov  canDur, eax
    mov  canT, 0
    mov  canActive, 1
    ret
World_ThrowCan ENDP

;------------------------------------------------------------------------------
; World_OpenVault : every vault door becomes an open door
;------------------------------------------------------------------------------
World_OpenVault PROC USES ebx
    xor  ebx, ebx
vLoop:
    cmp  levelMap[ebx], T_VAULTDOOR
    jne  next
    mov  levelMap[ebx], T_OPENDOOR
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    add  edx, TILE/2
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    INVOKE World_Particles, edx, eax, COL_GOLD, 20
next:
    inc  ebx
    cmp  ebx, MAP_SIZE
    jl   vLoop
    INVOKE World_Toast, ADDR msgVault, COL_GOLD
    ret
World_OpenVault ENDP

;==============================================================================
; World_Update : one frame
;==============================================================================
World_Update PROC USES ebx esi
    ; ---- lasers switch on and off on a timer ----
    dec  laserTimer
    jg   lasersDone
    xor  laserActive, 1                     ; XOR toggles the flag
    mov  eax, laserOnT
    cmp  laserActive, 0
    jne  @F
    mov  eax, laserOffT
@@: mov  laserTimer, eax
lasersDone:

    ; ---- alarm countdown ----
    cmp  alarmTimer, 0
    je   noAlarm
    dec  alarmTimer
    jnz  noAlarm
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 0
    ENDIF
noAlarm:

    ; ---- screen shake ----
    mov  viewOX, 0
    mov  viewOY, 0
    cmp  shakeTimer, 0
    je   noShake
    dec  shakeTimer
    INVOKE Rng_Range, 5
    sub  eax, 2
    mov  viewOX, eax
    INVOKE Rng_Range, 5
    sub  eax, 2
    mov  viewOY, eax
noShake:

    cmp  toastTimer, 0
    je   @F
    dec  toastTimer
@@:
    ; ---- particles: move + gravity ----
    mov  esi, OFFSET particles
    mov  ecx, MAX_PARTICLES
pLoop:
    ASSUME esi:PTR PARTICLE
    cmp  [esi].life, 0
    je   pNext
    dec  [esi].life
    mov  eax, [esi].vx
    add  [esi].x, eax
    add  [esi].vy, GRAVITY
    mov  eax, [esi].vy
    add  [esi].y, eax
pNext:
    ASSUME esi:NOTHING
    add  esi, SIZEOF PARTICLE
    loop pLoop

    ; ---- rings grow ----
    mov  esi, OFFSET rings
    mov  ecx, MAX_RINGS
rLoop:
    ASSUME esi:PTR RING
    cmp  [esi].maxR, 0
    je   rNext
    add  [esi].r, 2
    mov  eax, [esi].r
    cmp  eax, [esi].maxR
    jb   rNext
    mov  [esi].maxR, 0
rNext:
    ASSUME esi:NOTHING
    add  esi, SIZEOF RING
    loop rLoop

    ; ---- flying can ----
    cmp  canActive, 0
    je   done
    inc  canT
    mov  eax, canT
    cmp  eax, canDur
    jb   done
    mov  canActive, 0
    mov  ebx, canToX
    add  ebx, TILE/2
    mov  esi, canToY
    add  esi, TILE/2
    INVOKE World_Particles, ebx, esi, COL_AMBER, 10
    mPlay SFX_CLATTER
    mLog "Noise maker landed - guards will investigate"
    mov  eax, canToX
    sar  eax, TILE_SHIFT
    mov  ecx, canToY
    sar  ecx, TILE_SHIFT
    INVOKE Noise_Emit, eax, ecx, 7
done:
    ret
World_Update ENDP

;==============================================================================
; Drawing
;==============================================================================
; MapToScreen : EAX = map x, EDX = map y  ->  EAX, EDX screen coordinates
MapToScreen PROC
    add  eax, viewOX
    add  edx, HUD_H
    add  edx, viewOY
    ret
MapToScreen ENDP

;------------------------------------------------------------------------------
; World_DrawItems : floor items gently bobbing up and down
;------------------------------------------------------------------------------
World_DrawItems PROC USES ebx esi edi
    LOCAL sx:SDWORD, sy:SDWORD
    xor  ebx, ebx
iLoop:
    movzx esi, itemMap[ebx]
    test esi, esi
    jz   next
    ; screen position of the tile
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    shl  eax, TILE_SHIFT
    xchg eax, edx                           ; EAX = x, EDX = y
    call MapToScreen
    mov  sx, eax
    ; bob: offset 0,-1,-2,-1 from ((frame/10 + tile) AND 3)
    mov  eax, frameCount
    xor  ecx, ecx
    push edx
    mov  ecx, 10
    xor  edx, edx
    div  ecx
    pop  edx
    add  eax, ebx
    and  eax, 3
    cmp  eax, 3
    jne  @F
    mov  eax, 1
@@: sub  edx, eax
    mov  sy, edx

    cmp  esi, I_KEY_Y
    ja   notCard
    lea  eax, [esi-1]
    mov  edi, COL_RED
    cmp  eax, 1
    jne  @F
    mov  edi, COL_BLUE
@@: cmp  eax, 2
    jne  @F
    mov  edi, COL_GOLD
@@: INVOKE DrawSpriteEx, SPR_KEYCARD, sx, sy, 1, edi, 0
    jmp  next
notCard:
    mov  eax, SPR_CASH
    cmp  esi, I_GOLD
    jne  @F
    mov  eax, SPR_GOLD
@@: cmp  esi, I_DIAMOND
    jne  @F
    mov  eax, SPR_DIAMOND
@@: cmp  esi, I_CAN
    jne  @F
    mov  eax, SPR_CAN
@@: INVOKE DrawSprite, eax, sx, sy, 0
    ; the diamond twinkles
    cmp  esi, I_DIAMOND
    jne  next
    test frameCount, 16
    jz   next
    mov  eax, sx
    add  eax, 10
    mov  edx, sy
    add  edx, 3
    INVOKE FillRect, eax, edx, 2, 2, COL_WHITE
next:
    inc  ebx
    cmp  ebx, MAP_SIZE
    jl   iLoop
    ret
World_DrawItems ENDP

;------------------------------------------------------------------------------
; World_DrawLasers : glowing red beams while the lasers are on
;------------------------------------------------------------------------------
World_DrawLasers PROC USES ebx esi edi
    LOCAL sx:SDWORD, sy:SDWORD, tx:SDWORD, ty:SDWORD, glow:DWORD
    cmp  laserActive, 0
    je   done
    ; flicker: glow alpha 50..80 using bits of the frame counter
    mov  eax, frameCount
    and  eax, 7
    shl  eax, 2
    add  eax, 50
    shl  eax, 24
    or   eax, 00FF4D5Eh
    mov  glow, eax
    xor  ebx, ebx
lLoop:
    cmp  levelMap[ebx], T_LASER
    jne  next
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    mov  tx, edx
    mov  ty, eax
    shl  edx, TILE_SHIFT
    shl  eax, TILE_SHIFT
    xchg eax, edx
    call MapToScreen
    mov  sx, eax
    mov  sy, edx
    INVOKE Level_LaserRot, tx, ty
    test eax, eax
    jnz  vertical
    mov  eax, sy
    add  eax, 5
    INVOKE FillRect, sx, eax, TILE, 6, glow
    mov  eax, sy
    add  eax, 7
    INVOKE FillRect, sx, eax, TILE, 2, 0FFFF8090h
    jmp  next
vertical:
    mov  eax, sx
    add  eax, 5
    INVOKE FillRect, eax, sy, 6, TILE, glow
    mov  eax, sx
    add  eax, 7
    INVOKE FillRect, eax, sy, 2, TILE, 0FFFF8090h
next:
    inc  ebx
    cmp  ebx, MAP_SIZE
    jl   lLoop
done:
    ret
World_DrawLasers ENDP

;------------------------------------------------------------------------------
; DrawRing : one expanding noise ring as a circle of points (sin/cos tables)
;   ESI = ring
;------------------------------------------------------------------------------
DrawRing PROC USES ebx edi
    LOCAL cx1:SDWORD, cy1:SDWORD, rad:DWORD, tmp:SDWORD, alpha:DWORD
    ASSUME esi:PTR RING
    mov  eax, [esi].x
    mov  edx, [esi].y
    call MapToScreen
    mov  cx1, eax
    mov  cy1, edx
    mov  eax, [esi].r
    mov  rad, eax
    ; fade out: alpha = 255 - 255 * r / maxR
    mov  eax, [esi].r
    mov  ecx, 255
    mul  ecx
    div  [esi].maxR
    mov  ecx, 255
    sub  ecx, eax
    mClamp ecx, 0, 255
    shl  ecx, 24
    mov  eax, [esi].color
    and  eax, 00FFFFFFh
    or   eax, ecx
    mov  alpha, eax
    ASSUME esi:NOTHING
    ; build the point list
    mov  edi, OFFSET ringPts
    xor  ebx, ebx
ptLoop:
    imul eax, ebx, 10                       ; 36 points, one every 10 degrees
    fld  cosTab[eax*4]
    fimul rad
    fiadd cx1
    fistp tmp
    mov  ecx, tmp
    mov  (SDL_Point PTR [edi]).x, ecx
    fld  sinTab[eax*4]
    fimul rad
    fiadd cy1
    fistp tmp
    mov  ecx, tmp
    mov  (SDL_Point PTR [edi]).y, ecx
    add  edi, SIZEOF SDL_Point
    inc  ebx
    cmp  ebx, RING_POINTS
    jl   ptLoop
    INVOKE SetDrawColor, alpha
    INVOKE SDL_RenderDrawPoints, hRenderer, ADDR ringPts, RING_POINTS
    ret
DrawRing ENDP

;------------------------------------------------------------------------------
; World_DrawEffects : particles, rings, the flying can, toast, alarm tint
;------------------------------------------------------------------------------
World_DrawEffects PROC USES ebx esi edi
    LOCAL sx:SDWORD, w:DWORD

    ; ---- particles ----
    mov  esi, OFFSET particles
    mov  ebx, MAX_PARTICLES
pLoop:
    ASSUME esi:PTR PARTICLE
    cmp  [esi].life, 0
    je   pNext
    mov  eax, [esi].x
    sar  eax, 8
    mov  edx, [esi].y
    sar  edx, 8
    call MapToScreen
    INVOKE FillRect, eax, edx, 2, 2, [esi].color
pNext:
    ASSUME esi:NOTHING
    add  esi, SIZEOF PARTICLE
    dec  ebx
    jnz  pLoop

    ; ---- rings ----
    mov  esi, OFFSET rings
    mov  ebx, MAX_RINGS
rLoop:
    cmp  (RING PTR [esi]).maxR, 0
    je   @F
    call DrawRing
@@: add  esi, SIZEOF RING
    dec  ebx
    jnz  rLoop

    ; ---- flying can: straight line + parabola height ----
    cmp  canActive, 0
    je   noCan
    ; x = from + (to-from)*t/dur
    mov  eax, canToX
    sub  eax, canFromX
    imul canT
    idiv canDur
    add  eax, canFromX
    mov  sx, eax
    mov  eax, canToY
    sub  eax, canFromY
    imul canT
    idiv canDur
    add  eax, canFromY
    ; height = 4 * 20 * t * (dur - t) / dur^2
    mov  ebx, eax
    mov  eax, canDur
    sub  eax, canT
    imul canT
    imul eax, 80
    mov  ecx, canDur
    imul ecx, ecx
    cdq
    idiv ecx
    sub  ebx, eax
    mov  eax, sx
    mov  edx, ebx
    call MapToScreen
    INVOKE DrawSprite, SPR_CAN, eax, edx, 0
noCan:

    ; ---- toast message ----
    cmp  toastTimer, 0
    je   noToast
    INVOKE TextWidth, ADDR toastText, 1
    add  eax, 16
    mov  w, eax
    mov  ecx, SCREEN_W
    sub  ecx, eax
    sar  ecx, 1
    INVOKE FillRect, ecx, SCREEN_H - 26, w, 17, 0D00A0F22h
    mov  ecx, SCREEN_W
    sub  ecx, w
    sar  ecx, 1
    INVOKE DrawRect, ecx, SCREEN_H - 26, w, 17, toastColor
    INVOKE DrawTextC, ADDR toastText, SCREEN_H - 21, 1, toastColor
noToast:

    ; ---- alarm: pulsing red light over the whole map ----
    cmp  alarmTimer, 0
    je   done
    mov  eax, frameCount
    and  eax, 31
    cmp  eax, 16
    jb   @F
    mov  ecx, 32
    sub  ecx, eax
    mov  eax, ecx
@@: shl  eax, 2                             ; 0..64
    add  eax, 20
    shl  eax, 24
    or   eax, 00FF1020h
    INVOKE FillRect, 0, HUD_H, SCREEN_W, MAP_PX_H, eax
done:
    ret
World_DrawEffects ENDP

END
