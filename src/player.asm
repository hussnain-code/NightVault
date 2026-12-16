;==============================================================================
; player.asm  -  the thief: movement, collisions, doors, pickups, hiding,
;                throwing noise makers, footstep noise
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Controls: WASD / arrows move, SHIFT sneak (silent, slower),
;           E interact (locker / terminal), Q throw a noise-maker can
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Player_Reset, Player_Update, Player_Draw

WALK_SPEED  EQU 2
SNEAK_SPEED EQU 1
STEP_FRAMES EQU 22                      ; a footstep every 22 frames when walking
STEP_NOISE  EQU 2                       ; footstep loudness (tiles)
CAN_NOISE   EQU 7                       ; a can clattering is loud
THROW_RANGE EQU 6                       ; tiles
; hit box inside the 16x16 sprite
HB_LEFT     EQU 3
HB_RIGHT    EQU 12
HB_TOP      EQU 5
HB_BOTTOM   EQU 15

.data
plX         SDWORD 0
plY         SDWORD 0
plHidden    DWORD 0
plKeys      DWORD 0                     ; bit 0 red, bit 1 blue, bit 2 yellow
plLoot      DWORD 0
plDiamond   DWORD 0
plCans      DWORD 2
plFlip      DWORD 0
plMoving    DWORD 0
plSneak     DWORD 0
plTile      DWORD 0
plFacing    DWORD 0                     ; 0 right, 1 down, 2 left, 3 up
plAnim      DWORD 0
stepTimer   DWORD STEP_FRAMES
msgTimer    DWORD 0

; direction vectors for the 4 facings (array of SDWORD pairs)
facingDX    SDWORD 1, 0, -1, 0
facingDY    SDWORD 0, 1, 0, -1

; keycard names - a 2-D array of strings, 8 bytes per row
keyNames    BYTE "RED",0,0,0,0,0
            BYTE "BLUE",0,0,0,0
            BYTE "YELLOW",0,0
keyColors   DWORD COL_RED, COL_BLUE, COL_GOLD
toastBuf    BYTE 48 DUP(0)
sGot        BYTE " KEYCARD ACQUIRED",0
sNeed       BYTE "LOCKED - NEED ",0
sKey        BYTE " KEYCARD",0
sDoorOpen   BYTE "Door unlocked",0

.code
;------------------------------------------------------------------------------
Player_Reset PROC tx:DWORD, ty:DWORD
    mov  eax, tx
    shl  eax, TILE_SHIFT
    mov  plX, eax
    mov  eax, ty
    shl  eax, TILE_SHIFT
    mov  plY, eax
    xor  eax, eax
    mov  plHidden, eax
    mov  plKeys, eax
    mov  plLoot, eax
    mov  plDiamond, eax
    mov  plFlip, eax
    mov  plMoving, eax
    mov  plSneak, eax
    mov  plFacing, eax
    mov  plAnim, eax
    mov  msgTimer, eax
    mov  plCans, 2
    mov  stepTimer, STEP_FRAMES
    call UpdateTile
    ret
Player_Reset ENDP

; UpdateTile : plTile = tile under the centre of the player
UpdateTile PROC
    mov  eax, plY
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    mov  ecx, plX
    add  ecx, TILE/2
    sar  ecx, TILE_SHIFT
    mTileIndex edx, ecx, eax
    mov  plTile, edx
    ret
UpdateTile ENDP

;------------------------------------------------------------------------------
; Blocked nx, ny -> EAX = 0 free, else 1 + tile index of a blocking tile
;   Tests the four corners of the hit box.
;------------------------------------------------------------------------------
Blocked PROC USES ebx esi edi nx:SDWORD, ny:SDWORD
    LOCAL cxs[4]:SDWORD, cys[4]:SDWORD
    mov  eax, nx
    add  eax, HB_LEFT
    mov  cxs[0], eax
    mov  cxs[8], eax
    mov  eax, nx
    add  eax, HB_RIGHT
    mov  cxs[4], eax
    mov  cxs[12], eax
    mov  eax, ny
    add  eax, HB_TOP
    mov  cys[0], eax
    mov  cys[4], eax
    mov  eax, ny
    add  eax, HB_BOTTOM
    mov  cys[8], eax
    mov  cys[12], eax
    xor  esi, esi
cornerLoop:
    mov  ebx, cxs[esi*4]
    mov  edi, cys[esi*4]
    INVOKE Level_IsSolidPx, ebx, edi
    test eax, eax
    jnz  hit
    inc  esi
    cmp  esi, 4
    jl   cornerLoop
    xor  eax, eax
    ret
hit:
    sar  ebx, TILE_SHIFT
    sar  edi, TILE_SHIFT
    mTileIndex eax, ebx, edi
    inc  eax
    ret
Blocked ENDP

;------------------------------------------------------------------------------
; TryDoor tileIdx : the player bumped into a solid tile - is it a door we can
; open?  Keycard bits are tested with BT.
;------------------------------------------------------------------------------
TryDoor PROC USES ebx esi tileIdx:DWORD
    mov  ebx, tileIdx
    movzx eax, levelMap[ebx]
    cmp  eax, T_DOOR_R
    jb   done
    cmp  eax, T_DOOR_Y
    ja   done
    sub  eax, T_DOOR_R                      ; 0 red, 1 blue, 2 yellow
    mov  esi, eax
    bt   plKeys, esi                        ; CF = do we own this keycard?
    jnc  noKey
    mov  levelMap[ebx], T_OPENDOOR
    mPlay SFX_DOOR
    INVOKE World_Toast, ADDR sDoorOpen, COL_GREEN
    ; sparks at the door
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    add  edx, TILE/2
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    INVOKE World_Particles, edx, eax, keyColors[esi*4], 14
    jmp  done
noKey:
    cmp  msgTimer, 0
    jne  done
    mov  msgTimer, 90
    INVOKE StrCopy, ADDR toastBuf, ADDR sNeed
    lea  eax, keyNames[esi*8]               ; row esi of the 2-D string array
    INVOKE StrCat, ADDR toastBuf, eax
    INVOKE StrCat, ADDR toastBuf, ADDR sKey
    INVOKE World_Toast, ADDR toastBuf, keyColors[esi*4]
    mPlay SFX_FAIL
done:
    ret
TryDoor ENDP

;------------------------------------------------------------------------------
; Pickup : collect the item on plTile
;------------------------------------------------------------------------------
Pickup PROC USES ebx esi
    LOCAL cx1:SDWORD, cy1:SDWORD
    mov  ebx, plTile
    movzx esi, itemMap[ebx]
    test esi, esi
    jz   done
    mov  itemMap[ebx], I_NONE
    mov  eax, plX
    add  eax, TILE/2
    mov  cx1, eax
    mov  eax, plY
    add  eax, TILE/2
    mov  cy1, eax

    cmp  esi, I_KEY_Y
    ja   notKey
    ; keycard: set its bit with BTS
    mov  eax, esi
    dec  eax
    bts  plKeys, eax
    push eax
    lea  eax, keyNames[eax*8]
    INVOKE StrCopy, ADDR toastBuf, eax
    INVOKE StrCat, ADDR toastBuf, ADDR sGot
    pop  eax
    mov  ebx, keyColors[eax*4]
    INVOKE World_Toast, ADDR toastBuf, ebx
    INVOKE World_Particles, cx1, cy1, ebx, 16
    mPlay SFX_KEY
    jmp  done
notKey:
    cmp  esi, I_CASH
    jne  @F
    add  plLoot, 250
    INVOKE World_Particles, cx1, cy1, COL_GREEN, 12
    mToast COL_GREEN, "+$250"
    mPlay SFX_PICKUP
    jmp  done
@@: cmp  esi, I_GOLD
    jne  @F
    add  plLoot, 1000
    INVOKE World_Particles, cx1, cy1, COL_GOLD, 18
    mToast COL_GOLD, "+$1000  GOLD BAR"
    mPlay SFX_PICKUP
    jmp  done
@@: cmp  esi, I_DIAMOND
    jne  @F
    mov  plDiamond, 1
    INVOKE World_Particles, cx1, cy1, COL_CYAN, 40
    mToast COL_CYAN, "THE NIGHT DIAMOND IS YOURS - ESCAPE!"
    mLog "Diamond stolen."
    mPlay SFX_HACKOK
    jmp  done
@@: cmp  esi, I_CAN
    jne  done
    inc  plCans
    mToast COL_TEXT, "+1 NOISE MAKER"
    mPlay SFX_PICKUP
done:
    ret
Pickup ENDP

;------------------------------------------------------------------------------
; ThrowCan : throw a noise maker up to THROW_RANGE tiles in the facing
; direction; it stops in front of the first solid tile.
;------------------------------------------------------------------------------
ThrowCan PROC USES ebx esi edi
    LOCAL tx:SDWORD, ty:SDWORD
    cmp  plCans, 0
    jne  haveCan
    mToast COL_MUTED, "NO NOISE MAKERS LEFT"
    ret
haveCan:
    dec  plCans
    mov  eax, plX
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    mov  tx, eax
    mov  eax, plY
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    mov  ty, eax
    mov  esi, plFacing
    mov  ebx, facingDX[esi*4]
    mov  edi, facingDY[esi*4]
    mov  ecx, THROW_RANGE
flyLoop:
    push ecx
    mov  eax, tx
    add  eax, ebx
    mov  edx, ty
    add  edx, edi
    INVOKE Level_IsSolid, eax, edx
    pop  ecx
    test eax, eax
    jnz  landed
    add  tx, ebx
    add  ty, edi
    loop flyLoop
landed:
    mov  eax, tx
    shl  eax, TILE_SHIFT
    mov  ecx, ty
    shl  ecx, TILE_SHIFT
    INVOKE World_ThrowCan, plX, plY, eax, ecx
    mPlay SFX_THROW
    ret
ThrowCan ENDP

;------------------------------------------------------------------------------
; Interact : E key - locker or hacking terminal
;------------------------------------------------------------------------------
Interact PROC USES ebx esi
    ; inside a locker -> step out
    cmp  plHidden, 0
    je   notHidden
    mov  plHidden, 0
    mToast COL_TEXT, "You leave the locker"
    mPlay SFX_DOOR
    ret
notHidden:
    mov  ebx, plTile
    cmp  levelMap[ebx], T_LOCKER
    jne  tryTerminal
    ; hide: snap onto the locker tile
    mov  plHidden, 1
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    mov  plX, edx
    shl  eax, TILE_SHIFT
    mov  plY, eax
    mToast COL_CYAN, "Hidden in a locker - press E to leave"
    mPlay SFX_DOOR
    ret
tryTerminal:
    ; a terminal on any of the 4 neighbouring tiles?
    xor  esi, esi
nLoop:
    mov  eax, plX
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    add  eax, facingDX[esi*4]
    mov  ecx, plY
    add  ecx, TILE/2
    sar  ecx, TILE_SHIFT
    add  ecx, facingDY[esi*4]
    INVOKE Level_TileAt, eax, ecx
    cmp  eax, T_TERMINAL
    je   foundTerm
    inc  esi
    cmp  esi, 4
    jl   nLoop
    ret
foundTerm:
    ; is there still a closed vault door in the level?  (SCASB search)
    push edi
    mov  edi, OFFSET levelMap
    mov  ecx, MAP_SIZE
    mov  al, T_VAULTDOOR
    cld
    repne scasb
    pop  edi
    jne  alreadyOpen
    INVOKE Hack_Start, hackRows
    INVOKE Game_SetState, ST_HACK
    ret
alreadyOpen:
    mToast COL_GREEN, "Vault is already open"
    ret
Interact ENDP

;==============================================================================
; Player_Update : one frame of input + movement
;==============================================================================
Player_Update PROC USES ebx esi edi
    LOCAL mx:SDWORD, my:SDWORD, spd:DWORD
    cmp  msgTimer, 0
    je   @F
    dec  msgTimer
@@:
    INVOKE KeyHit, SC_E
    test eax, eax
    jz   @F
    call Interact
@@: cmp  plHidden, 0
    jne  afterMove                          ; no moving while hidden

    INVOKE KeyHit, SC_Q
    test eax, eax
    jz   @F
    call ThrowCan
@@:
    ; ---- read direction keys ----
    mov  mx, 0
    mov  my, 0
    mKeyHeld SC_W
    mov  ebx, eax
    mKeyHeld SC_UP
    or   ebx, eax
    jz   @F
    dec  my
    mov  plFacing, 3
@@: mKeyHeld SC_S
    mov  ebx, eax
    mKeyHeld SC_DOWN
    or   ebx, eax
    jz   @F
    inc  my
    mov  plFacing, 1
@@: mKeyHeld SC_A
    mov  ebx, eax
    mKeyHeld SC_LEFT
    or   ebx, eax
    jz   @F
    dec  mx
    mov  plFacing, 2
    mov  plFlip, 1
@@: mKeyHeld SC_D
    mov  ebx, eax
    mKeyHeld SC_RIGHT
    or   ebx, eax
    jz   @F
    inc  mx
    mov  plFacing, 0
    mov  plFlip, 0
@@:
    ; sneaking with SHIFT
    mKeyHeld SC_LSHIFT
    mov  ebx, eax
    mKeyHeld SC_RSHIFT
    or   eax, ebx
    setnz al
    movzx eax, al
    mov  plSneak, eax
    mov  spd, WALK_SPEED
    test eax, eax
    jz   @F
    mov  spd, SNEAK_SPEED
@@:
    mov  eax, mx
    or   eax, my
    setnz al
    movzx eax, al
    mov  plMoving, eax

    ; ---- move along X ----
    mov  eax, mx
    imul eax, spd                           ; IMUL leaves ZF undefined -> TEST
    test eax, eax
    jz   moveY
    add  eax, plX
    mov  ebx, eax
    INVOKE Blocked, ebx, plY
    test eax, eax
    jnz  blockX
    mov  plX, ebx
    jmp  moveY
blockX:
    dec  eax
    INVOKE TryDoor, eax
moveY:
    mov  eax, my
    imul eax, spd
    test eax, eax
    jz   moved
    add  eax, plY
    mov  ebx, eax
    INVOKE Blocked, plX, ebx
    test eax, eax
    jnz  blockY
    mov  plY, ebx
    jmp  moved
blockY:
    dec  eax
    INVOKE TryDoor, eax
moved:
    call UpdateTile
    cmp  plMoving, 0
    je   afterMove
    inc  plAnim

    ; ---- footsteps make noise unless sneaking ----
    cmp  plSneak, 0
    jne  afterMove
    dec  stepTimer
    jnz  afterMove
    mov  stepTimer, STEP_FRAMES
    mov  eax, plX
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    mov  ecx, plY
    add  ecx, TILE/2
    sar  ecx, TILE_SHIFT
    INVOKE Noise_Emit, eax, ecx, STEP_NOISE
    mPlay SFX_STEP

afterMove:
    call Pickup

    ; ---- lasers ----
    cmp  laserActive, 0
    je   noLaser
    cmp  plHidden, 0
    jne  noLaser
    mov  ebx, plTile
    cmp  levelMap[ebx], T_LASER
    jne  noLaser
    INVOKE World_TriggerAlarm, ebx
noLaser:

    ; ---- exit ----
    mov  ebx, plTile
    cmp  levelMap[ebx], T_EXIT
    jne  done
    cmp  plDiamond, 0
    jne  escaped
    cmp  msgTimer, 0
    jne  done
    mov  msgTimer, 120
    mToast COL_AMBER, "STEAL THE DIAMOND FIRST!"
    jmp  done
escaped:
    INVOKE Game_FinishLevel
done:
    ret
Player_Update ENDP

;------------------------------------------------------------------------------
; Player_Draw
;------------------------------------------------------------------------------
Player_Draw PROC USES ebx
    LOCAL sx:SDWORD, sy:SDWORD
    cmp  plHidden, 0
    jne  done                               ; the locker sprite shows the eyes
    mov  eax, plX
    add  eax, viewOX
    mov  sx, eax
    mov  eax, plY
    add  eax, HUD_H
    add  eax, viewOY
    mov  sy, eax
    ; soft shadow under the feet
    mov  eax, sx
    add  eax, 3
    mov  ecx, sy
    add  ecx, 14
    INVOKE FillRect, eax, ecx, 10, 2, 70000000h
    ; frame: walking animation only while moving
    mov  ebx, SPR_PLAYER0
    cmp  plMoving, 0
    je   @F
    mov  eax, plAnim
    shr  eax, 3
    and  eax, 1
    add  ebx, eax
@@: ; sneaking -> drawn semi-transparent
    mov  eax, 0FFFFFFFFh
    cmp  plSneak, 0
    je   @F
    mov  eax, 0A0FFFFFFh
@@: INVOKE DrawSpriteEx, ebx, sx, sy, 1, eax, plFlip
done:
    ret
Player_Draw ENDP

END
