;==============================================================================
; guards.asm  -  guard AI, vision cones and security cameras
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Every guard runs a small state machine:
;
;   PATROL --(reach waypoint)--> WAIT --(timer)--> PATROL ...
;     |  sees you a little / hears a noise
;     v
;   SUSPICIOUS "?" --(timer)--> INVESTIGATE --(arrive)--> SEARCH --> PATROL
;     |  suspicion reaches 100 (or an alarm goes off)
;     v
;   ALERT "!"  chases you along a BFS path, re-planned 4 times a second
;     |  loses you for 3 seconds
;     v
;   SEARCH (looks around the last known spot) --> back to PATROL
;
; Vision = distance check (FSQRT) + angle check (FPATAN) + line of sight
; (march along the line, stop at walls).  The torch light is a fan of
; triangles drawn with SDL_RenderGeometry: bright at the guard, fading out.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Guards_Reset, Guards_Add, Guards_AddWaypoint, Cameras_Add, Guards_Update
PUBLIC Guards_Draw, Guards_DrawCones, Guards_Alert, Guards_HearNoise, Vision_LOS

TURN_SPEED      EQU 7                   ; degrees per frame
CONE_RAYS       EQU 20
CATCH_DIST      EQU 11                  ; pixels between centres = caught
LOST_FRAMES     EQU 180                 ; 3 s without seeing you -> search
REPATH_FRAMES   EQU 15

.data
guards      GUARD MAX_GUARDS DUP(<>)    ; array of structures
guardCount  DWORD 0
cameras     CAMERA MAX_CAMERAS DUP(<>)
cameraCount DWORD 0
alertMeter  DWORD 0                     ; 0..100 shown on the HUD
timesSpotted DWORD 0
playerCaught DWORD 0

coneVerts   SDL_Vertex CONE_RAYS * 3 DUP(<>)
coneR       DWORD 0
coneG       DWORD 0
coneB       DWORD 0
coneA       DWORD 0

msgSpotted  BYTE "Guard spotted the thief - ALERT!",0
msgHeard    BYTE "Guard heard a noise - investigating",0
msgLost     BYTE "Guard lost the thief - searching",0
strQ        BYTE "?",0
strX        BYTE "!",0

.code
;==============================================================================
; Set-up
;==============================================================================
Guards_Reset PROC USES edi
    mov  edi, OFFSET guards
    mov  ecx, SIZEOF guards
    xor  eax, eax
    cld
    rep  stosb
    mov  edi, OFFSET cameras
    mov  ecx, SIZEOF cameras
    rep  stosb
    mov  guardCount, 0
    mov  cameraCount, 0
    mov  alertMeter, 0
    mov  timesSpotted, 0
    mov  playerCaught, 0
    ret
Guards_Reset ENDP

; GuardPtr : EAX = guard index -> ESI = address of guards[index]
GuardPtr PROC
    imul eax, SIZEOF GUARD
    lea  esi, guards[eax]
    ret
GuardPtr ENDP

;------------------------------------------------------------------------------
; Guards_Add tx, ty -> EAX = guard index (or -1 when the array is full)
;------------------------------------------------------------------------------
Guards_Add PROC USES esi tx:DWORD, ty:DWORD
    mov  eax, guardCount
    cmp  eax, MAX_GUARDS
    jl   room
    mov  eax, -1
    ret
room:
    call GuardPtr
    ASSUME esi:PTR GUARD
    mov  eax, tx
    mov  [esi].wpX[0], al
    shl  eax, TILE_SHIFT
    mov  [esi].px, eax
    mov  eax, ty
    mov  [esi].wpY[0], al
    shl  eax, TILE_SHIFT
    mov  [esi].py, eax
    mov  [esi].wpCount, 1
    mov  [esi].wpIndex, 0
    mov  [esi].state, GS_WAIT
    mov  [esi].timer, 40
    mov  [esi].speed, 1
    mov  [esi].angle, 0
    mov  [esi].goalAngle, 0
    mov  [esi].suspicion, 0
    mov  [esi].pathLen, 0
    mov  [esi].snapTile, 0
    mov  [esi].pathPos, 0
    ASSUME esi:NOTHING
    mov  eax, guardCount
    inc  guardCount
    ret
Guards_Add ENDP

Guards_AddWaypoint PROC USES esi idx:DWORD, tx:DWORD, ty:DWORD
    mov  eax, idx
    call GuardPtr
    ASSUME esi:PTR GUARD
    mov  ecx, [esi].wpCount
    cmp  ecx, MAX_WAYPOINTS
    jge  full
    mov  eax, tx
    mov  [esi].wpX[ecx], al
    mov  eax, ty
    mov  [esi].wpY[ecx], al
    inc  [esi].wpCount
full:
    ASSUME esi:NOTHING
    ret
Guards_AddWaypoint ENDP

Cameras_Add PROC tx:DWORD, ty:DWORD, ang:DWORD
    mov  eax, cameraCount
    cmp  eax, MAX_CAMERAS
    jge  full
    imul eax, SIZEOF CAMERA
    lea  edx, cameras[eax]
    ASSUME edx:PTR CAMERA
    mov  eax, tx
    mov  [edx].tx, eax
    mov  eax, ty
    mov  [edx].ty, eax
    mov  eax, ang
    mov  [edx].baseAngle, eax
    mov  [edx].angle, eax
    mov  [edx].sweepDir, 1
    mov  [edx].meter, 0
    mov  [edx].flash, 0
    ASSUME edx:NOTHING
    inc  cameraCount
full:
    ret
Cameras_Add ENDP

;==============================================================================
; Vision helpers
;==============================================================================
;------------------------------------------------------------------------------
; Vision_LOS x1, y1, x2, y2 -> EAX = 1 if no wall between the two points.
;   Walk along the line in fixed point (16.16) steps of about 4 pixels.
;------------------------------------------------------------------------------
Vision_LOS PROC USES ebx esi edi x1:SDWORD, y1:SDWORD, x2:SDWORD, y2:SDWORD
    LOCAL steps:DWORD, sx:SDWORD, sy:SDWORD
    mov  eax, x2
    sub  eax, x1
    mov  ebx, y2
    sub  ebx, y1
    ; steps = max(|dx|, |dy|) / 4 + 1
    mov  ecx, eax
    mAbs ecx
    mov  edx, ebx
    mAbs edx
    cmp  ecx, edx
    cmovl ecx, edx
    shr  ecx, 2
    inc  ecx
    mov  steps, ecx
    ; per-step increments in 16.16 fixed point:  (dx << 16) / steps
    shl  eax, 16
    cdq
    idiv steps
    mov  sx, eax
    mov  eax, ebx
    shl  eax, 16
    cdq
    idiv steps
    mov  sy, eax
    mov  esi, x1
    shl  esi, 16
    mov  edi, y1
    shl  edi, 16
    mov  ecx, steps
losLoop:
    add  esi, sx
    add  edi, sy
    push ecx
    mov  eax, esi
    sar  eax, 16
    mov  edx, edi
    sar  edx, 16
    INVOKE Level_IsOpaquePx, eax, edx
    pop  ecx
    test eax, eax
    jnz  blocked
    loop losLoop
    mov  eax, 1
    ret
blocked:
    xor  eax, eax
    ret
Vision_LOS ENDP

;------------------------------------------------------------------------------
; SeesPlayer vx, vy, facing, range, fov : can a viewer at (vx,vy) see the player?
;   -> EAX = distance + 1 if seen, 0 if not  (parameters passed on the stack)
;------------------------------------------------------------------------------
SeesPlayer PROC USES ebx esi edi vx:SDWORD, vy:SDWORD, facing:SDWORD, range:DWORD, fov:DWORD
    LOCAL ddx:SDWORD, ddy:SDWORD, dist:DWORD
    cmp  plHidden, 0
    jne  no
    mov  eax, plX
    add  eax, TILE/2
    sub  eax, vx
    mov  ddx, eax
    mov  eax, plY
    add  eax, TILE/2
    sub  eax, vy
    mov  ddy, eax
    INVOKE Math_Dist, ddx, ddy
    mov  dist, eax
    cmp  eax, range
    ja   no
    cmp  eax, 20                            ; right next to you: always noticed
    jb   checkLos
    INVOKE Math_Angle, ddx, ddy
    INVOKE Math_AngleDiff, facing, eax
    mAbs eax
    cmp  eax, fov
    ja   no
checkLos:
    mov  eax, plX
    add  eax, TILE/2
    mov  ecx, plY
    add  ecx, TILE/2
    INVOKE Vision_LOS, vx, vy, eax, ecx
    test eax, eax
    jz   no
    mov  eax, dist
    inc  eax                                ; never 0 when seen
    ret
no:
    xor  eax, eax
    ret
SeesPlayer ENDP

;==============================================================================
; Movement helpers (guard pointer passed in ESI = register parameter)
;==============================================================================
; GuardTile : ESI = guard -> EAX = tile index under the guard's centre
GuardTile PROC
    ASSUME esi:PTR GUARD
    mov  eax, [esi].py
    add  eax, TILE/2
    sar  eax, TILE_SHIFT
    mov  ecx, [esi].px
    add  ecx, TILE/2
    sar  ecx, TILE_SHIFT
    imul eax, MAP_W
    add  eax, ecx
    ASSUME esi:NOTHING
    ret
GuardTile ENDP

; PlanPath : ESI = guard, EAX = goal tile.  Runs BFS into the guard's path.
PlanPath PROC USES ebx
    ASSUME esi:PTR GUARD
    mov  ebx, eax
    call GuardTile
    ; standing between two tiles? first walk back onto the tile's grid point
    mov  [esi].snapTile, 0
    mov  ecx, [esi].px
    or   ecx, [esi].py
    test ecx, TILE - 1
    jz   @F
    lea  ecx, [eax + 1]
    mov  [esi].snapTile, ecx
@@: lea  edx, [esi].path
    INVOKE BFS_FindPath, eax, ebx, edx, MAX_PATH
    cmp  eax, 0
    jge  @F
    xor  eax, eax                           ; unreachable -> stand still
@@: mov  [esi].pathLen, eax
    mov  [esi].pathPos, 0
    ASSUME esi:NOTHING
    ret
PlanPath ENDP

; PlanToWaypoint : ESI = guard.  Path to waypoint wpIndex.
PlanToWaypoint PROC
    ASSUME esi:PTR GUARD
    mov  ecx, [esi].wpIndex
    movzx eax, [esi].wpY[ecx]
    imul eax, MAP_W
    movzx edx, [esi].wpX[ecx]
    add  eax, edx
    call PlanPath
    ASSUME esi:NOTHING
    ret
PlanToWaypoint ENDP

;------------------------------------------------------------------------------
; FollowPath : ESI = guard.  Move one step along the BFS path.
;   EAX = 1 when the end of the path has been reached.
;------------------------------------------------------------------------------
FollowPath PROC USES ebx edi
    LOCAL tx:SDWORD, ty:SDWORD
    ASSUME esi:PTR GUARD
    mov  ecx, [esi].pathPos
    cmp  ecx, [esi].pathLen
    jl   moving
    mov  eax, 1
    jmp  done
moving:
    ; first centre on the tile we were standing on when the path was planned
    mov  eax, [esi].snapTile
    test eax, eax
    jz   aligned
    dec  eax
    jmp  haveTarget
aligned:
    movzx eax, [esi].path[ecx*2]
haveTarget:
    xor  edx, edx
    mov  ebx, MAP_W
    div  ebx                                ; EAX = y, EDX = x
    shl  edx, TILE_SHIFT
    mov  tx, edx
    shl  eax, TILE_SHIFT
    mov  ty, eax

    ; move along X first, then Y; step = min(speed, distance)
    mov  eax, tx
    sub  eax, [esi].px
    jz   moveY
    mov  ebx, eax
    mAbs ebx
    mov  edi, [esi].speed
    cmp  ebx, edi
    cmovl edi, ebx
    test eax, eax
    jns  right
    sub  [esi].px, edi
    mov  [esi].goalAngle, 180
    jmp  stepped
right:
    add  [esi].px, edi
    mov  [esi].goalAngle, 0
    jmp  stepped
moveY:
    mov  eax, ty
    sub  eax, [esi].py
    jz   reached
    mov  ebx, eax
    mAbs ebx
    mov  edi, [esi].speed
    cmp  ebx, edi
    cmovl edi, ebx
    test eax, eax
    jns  down
    sub  [esi].py, edi
    mov  [esi].goalAngle, 270
    jmp  stepped
down:
    add  [esi].py, edi
    mov  [esi].goalAngle, 90
stepped:
    inc  [esi].anim
    xor  eax, eax
    jmp  done
reached:
    ; standing exactly on the target tile -> aim for the next one
    cmp  [esi].snapTile, 0
    je   @F
    mov  [esi].snapTile, 0                  ; snapped, now follow the path
    xor  eax, eax
    jmp  done
@@: inc  [esi].pathPos
    xor  eax, eax
done:
    ASSUME esi:NOTHING
    ret
FollowPath ENDP

; TurnTowardsGoal : ESI = guard. Rotate angle towards goalAngle.
TurnTowardsGoal PROC
    ASSUME esi:PTR GUARD
    INVOKE Math_AngleDiff, [esi].angle, [esi].goalAngle
    mClamp eax, -TURN_SPEED, TURN_SPEED
    add  eax, [esi].angle
    add  eax, 360
    xor  edx, edx
    mov  ecx, 360
    div  ecx
    mov  [esi].angle, edx                   ; keep 0..359
    ASSUME esi:NOTHING
    ret
TurnTowardsGoal ENDP

; FaceTile : ESI = guard, EAX = tile -> goalAngle points at that tile
FaceTile PROC USES ebx
    ASSUME esi:PTR GUARD
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    shl  eax, TILE_SHIFT
    sub  edx, [esi].px
    sub  eax, [esi].py
    mov  ebx, edx
    or   ebx, eax
    jz   same
    INVOKE Math_Angle, edx, eax
    mov  [esi].goalAngle, eax
same:
    ASSUME esi:NOTHING
    ret
FaceTile ENDP

; GoAlert : ESI = guard.  Switch to the chase state.
GoAlert PROC
    ASSUME esi:PTR GUARD
    cmp  [esi].state, GS_ALERT
    je   already
    inc  timesSpotted
    mPlay SFX_ALERT
    INVOKE Dev_Log, ADDR msgSpotted
already:
    mov  [esi].state, GS_ALERT
    mov  [esi].suspicion, 100
    mov  [esi].speed, 2
    mov  [esi].timer, LOST_FRAMES
    mov  [esi].repath, 0
    mov  eax, plTile
    mov  [esi].lastSeen, eax
    ASSUME esi:NOTHING
    ret
GoAlert ENDP

;==============================================================================
; UpdateGuard : ESI = guard (register parameter).  One frame of AI.
;==============================================================================
UpdateGuard PROC USES ebx edi
    LOCAL seenDist:DWORD, gx:SDWORD, gy:SDWORD
    ASSUME esi:PTR GUARD

    ; ---------- eyes ----------
    mov  eax, [esi].px
    add  eax, TILE/2
    mov  gx, eax
    mov  eax, [esi].py
    add  eax, TILE/2
    mov  gy, eax
    INVOKE SeesPlayer, gx, gy, [esi].angle, GUARD_RANGE, GUARD_FOV
    mov  seenDist, eax

    ; ---------- caught? (touching distance, not hidden) ----------
    cmp  plHidden, 0
    jne  notTouch
    mov  eax, plX
    sub  eax, [esi].px
    mov  ecx, plY
    sub  ecx, [esi].py
    INVOKE Math_Dist, eax, ecx
    cmp  eax, CATCH_DIST
    jge  notTouch
    mov  playerCaught, 1
notTouch:
    ; hidden in a locker but the chasing guard saw you go in and reached it
    cmp  plHidden, 0
    je   @F
    cmp  [esi].state, GS_ALERT
    jne  @F
    mov  eax, plTile
    cmp  eax, [esi].lastSeen
    jne  @F
    call GuardTile
    cmp  eax, plTile
    jne  @F
    mov  playerCaught, 1
@@:
    ; ---------- suspicion meter ----------
    cmp  [esi].state, GS_ALERT
    je   stateMachine
    cmp  seenDist, 0
    je   decay
    mov  eax, 2
    cmp  seenDist, 48
    ja   @F
    add  eax, 3                             ; close by: notice much faster
@@: add  [esi].suspicion, eax
    mov  eax, plTile
    mov  [esi].lastSeen, eax
    cmp  [esi].suspicion, 100
    jb   notFull
    call GoAlert
    jmp  stateMachine
notFull:
    cmp  [esi].suspicion, 30
    jb   stateMachine
    cmp  [esi].state, GS_SUSPICIOUS
    je   stateMachine
    cmp  [esi].state, GS_PATROL
    je   becomeSusp
    cmp  [esi].state, GS_WAIT
    je   becomeSusp
    cmp  [esi].state, GS_SEARCH
    jne  stateMachine
becomeSusp:
    mov  [esi].state, GS_SUSPICIOUS
    mov  [esi].timer, 80
    mPlay SFX_HUH
    jmp  stateMachine
decay:
    cmp  [esi].suspicion, 0
    je   stateMachine
    dec  [esi].suspicion

    ; ---------- state machine ----------
stateMachine:
    mov  eax, [esi].state
    cmp  eax, GS_PATROL
    je   sPatrol
    cmp  eax, GS_WAIT
    je   sWait
    cmp  eax, GS_SUSPICIOUS
    je   sSusp
    cmp  eax, GS_INVESTIGATE
    je   sInvest
    cmp  eax, GS_ALERT
    je   sAlert
    jmp  sSearch

sPatrol:
    mov  [esi].speed, 1
    call FollowPath
    test eax, eax
    jz   turn
    mov  [esi].state, GS_WAIT
    mov  [esi].timer, 75
    jmp  turn

sWait:
    dec  [esi].timer
    mov  eax, [esi].timer
    cmp  eax, 50
    jne  @F
    mov  eax, [esi].angle
    add  eax, 60
    mov  [esi].goalAngle, eax
@@: cmp  [esi].timer, 25
    jne  @F
    mov  eax, [esi].angle
    sub  eax, 120
    add  eax, 360
    mov  [esi].goalAngle, eax
@@: cmp  [esi].timer, 0
    jg   turn
    ; next waypoint (if the guard has a route)
    cmp  [esi].wpCount, 1
    jg   nextWp
    mov  [esi].timer, 120
    jmp  turn
nextWp:
    mov  eax, [esi].wpIndex
    inc  eax
    xor  edx, edx
    div  [esi].wpCount                      ; (index + 1) MOD count
    mov  [esi].wpIndex, edx
    call PlanToWaypoint
    mov  [esi].state, GS_PATROL
    jmp  turn

sSusp:
    mov  eax, [esi].lastSeen
    call FaceTile
    dec  [esi].timer
    jg   turn
    mov  [esi].state, GS_INVESTIGATE
    mov  [esi].speed, 1
    mov  eax, [esi].lastSeen
    call PlanPath
    jmp  turn

sInvest:
    call FollowPath
    test eax, eax
    jz   turn
    mov  [esi].state, GS_SEARCH
    mov  [esi].timer, 150
    jmp  turn

sAlert:
    mov  [esi].speed, 2
    cmp  seenDist, 0
    je   notSeenNow
    mov  eax, plTile
    mov  [esi].lastSeen, eax
    mov  [esi].timer, LOST_FRAMES
notSeenNow:
    dec  [esi].repath
    jg   @F
    mov  [esi].repath, REPATH_FRAMES
    mov  eax, [esi].lastSeen
    call PlanPath
@@: call FollowPath
    dec  [esi].timer
    jg   turn
    ; lost the player
    mov  [esi].state, GS_SEARCH
    mov  [esi].timer, 180
    mov  [esi].suspicion, 60
    mov  [esi].speed, 1
    INVOKE Dev_Log, ADDR msgLost
    jmp  turn

sSearch:
    ; spin slowly, looking around
    mov  eax, [esi].angle
    add  eax, 4
    mov  [esi].goalAngle, eax
    dec  [esi].timer
    jg   turn
    mov  [esi].state, GS_PATROL
    mov  [esi].suspicion, 0
    call PlanToWaypoint

turn:
    call TurnTowardsGoal
    ASSUME esi:NOTHING
    ret
UpdateGuard ENDP

;------------------------------------------------------------------------------
; UpdateCamera : EDI = camera.  Sweep left/right, watch for the player.
;------------------------------------------------------------------------------
UpdateCamera PROC USES ebx
    LOCAL cx1:SDWORD, cy1:SDWORD
    ASSUME edi:PTR CAMERA
    ; sweep +-45 degrees around the base direction
    mov  eax, [edi].sweepDir
    add  [edi].angle, eax
    mov  eax, [edi].angle
    sub  eax, [edi].baseAngle
    cmp  eax, 45
    jl   @F
    mov  [edi].sweepDir, -1
@@: cmp  eax, -45
    jg   @F
    mov  [edi].sweepDir, 1
@@: cmp  [edi].flash, 0
    je   @F
    dec  [edi].flash
@@:
    mov  eax, [edi].tx
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    mov  cx1, eax
    mov  eax, [edi].ty
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    mov  cy1, eax
    ; normalise angle 0..359 for the vision test
    mov  eax, [edi].angle
    add  eax, 360
    xor  edx, edx
    mov  ecx, 360
    div  ecx
    INVOKE SeesPlayer, cx1, cy1, edx, CAM_RANGE, CAM_FOV
    test eax, eax
    jz   camDecay
    add  [edi].meter, 3
    cmp  [edi].meter, 60
    jb   camDone
    mov  [edi].meter, 0
    mov  [edi].flash, 90
    INVOKE World_TriggerAlarm, plTile
    jmp  camDone
camDecay:
    cmp  [edi].meter, 0
    je   camDone
    dec  [edi].meter
camDone:
    ASSUME edi:NOTHING
    ret
UpdateCamera ENDP

;==============================================================================
; Guards_Update : all guards + cameras.  EAX = 1 if the player was caught.
;==============================================================================
Guards_Update PROC USES ebx esi edi
    mov  playerCaught, 0
    mov  alertMeter, 0
    mov  ebx, guardCount
    test ebx, ebx
    jz   doCams
    mov  esi, OFFSET guards
gLoop:
    call UpdateGuard
    ASSUME esi:PTR GUARD
    mov  eax, [esi].suspicion
    cmp  [esi].state, GS_ALERT
    jne  @F
    mov  eax, 100
@@: cmp  eax, alertMeter
    jbe  @F
    mov  alertMeter, eax
@@: ASSUME esi:NOTHING
    add  esi, SIZEOF GUARD
    dec  ebx
    jnz  gLoop

doCams:
    mov  ecx, cameraCount
    jecxz done
    mov  edi, OFFSET cameras
cLoop:
    push ecx
    call UpdateCamera
    ASSUME edi:PTR CAMERA
    mov  eax, [edi].meter
    imul eax, 100
    xor  edx, edx
    mov  ecx, 60
    div  ecx                                ; meter as a percentage
    cmp  eax, alertMeter
    jbe  @F
    mov  alertMeter, eax
@@: ASSUME edi:NOTHING
    pop  ecx
    add  edi, SIZEOF CAMERA
    loop cLoop
done:
    cmp  alarmTimer, 0
    je   @F
    mov  alertMeter, 100
@@: mov  eax, playerCaught
    ret
Guards_Update ENDP

;------------------------------------------------------------------------------
; Guards_Alert tile : an alarm - every guard chases towards that tile
;------------------------------------------------------------------------------
Guards_Alert PROC USES ebx esi tileIdx:DWORD
    mov  ebx, guardCount
    test ebx, ebx
    jz   done
    mov  esi, OFFSET guards
aLoop:
    ASSUME esi:PTR GUARD
    mov  [esi].state, GS_ALERT
    mov  [esi].suspicion, 100
    mov  [esi].speed, 2
    mov  [esi].timer, LOST_FRAMES
    mov  [esi].repath, 0
    mov  eax, tileIdx
    mov  [esi].lastSeen, eax
    ASSUME esi:NOTHING
    add  esi, SIZEOF GUARD
    dec  ebx
    jnz  aLoop
done:
    ret
Guards_Alert ENDP

;------------------------------------------------------------------------------
; Guards_HearNoise srcTile : guards standing where the noise reached react
;------------------------------------------------------------------------------
Guards_HearNoise PROC USES ebx esi srcTile:DWORD
    mov  ebx, guardCount
    test ebx, ebx
    jz   done
    mov  esi, OFFSET guards
hLoop:
    ASSUME esi:PTR GUARD
    cmp  [esi].state, GS_ALERT
    je   next
    call GuardTile
    cmp  noiseMap[eax], 0
    je   next
    mov  eax, srcTile
    mov  [esi].lastSeen, eax
    mov  [esi].state, GS_SUSPICIOUS
    mov  [esi].timer, 45
    cmp  [esi].suspicion, 40
    jae  @F
    mov  [esi].suspicion, 40
@@: mPlay SFX_HUH
    INVOKE Dev_Log, ADDR msgHeard
next:
    ASSUME esi:NOTHING
    add  esi, SIZEOF GUARD
    dec  ebx
    jnz  hLoop
done:
    ret
Guards_HearNoise ENDP

;==============================================================================
; Drawing
;==============================================================================
;------------------------------------------------------------------------------
; RayLength cx, cy, angle, maxLen -> EAX = distance to the first wall
;   x = cx + cos(angle) * d ,  y = cy + sin(angle) * d   (FPU)
;------------------------------------------------------------------------------
RayLength PROC USES ebx esi cx1:SDWORD, cy1:SDWORD, ang:DWORD, maxLen:DWORD
    LOCAL d:DWORD, px:SDWORD, py:SDWORD
    mov  esi, ang
    mov  d, 4
rayLoop:
    mov  eax, d
    cmp  eax, maxLen
    jge  hitMax
    fld  cosTab[esi*4]
    fimul d
    fiadd cx1
    fistp px
    fld  sinTab[esi*4]
    fimul d
    fiadd cy1
    fistp py
    INVOKE Level_IsOpaquePx, px, py
    test eax, eax
    jnz  hit
    add  d, 3
    jmp  rayLoop
hit:
    mov  eax, d
    ret
hitMax:
    mov  eax, maxLen
    ret
RayLength ENDP

;------------------------------------------------------------------------------
; DrawCone cx, cy (map pixels), facing, fov, range
;   Builds CONE_RAYS triangles (centre, ray i, ray i+1) and draws them in one
;   SDL_RenderGeometry call.  The centre vertex is bright, the far edge is
;   transparent, so the GPU blends a smooth fading torch beam.
;------------------------------------------------------------------------------
DrawCone PROC USES ebx esi edi cx1:SDWORD, cy1:SDWORD, facing:SDWORD, fov:DWORD, range:DWORD
    LOCAL ang:SDWORD, stepA:DWORD, ray:DWORD, len:DWORD
    LOCAL sx:SDWORD, sy:SDWORD, prevX:REAL4, prevY:REAL4, curX:REAL4, curY:REAL4

    mov  eax, cx1
    add  eax, viewOX
    mov  sx, eax
    mov  eax, cy1
    add  eax, HUD_H
    add  eax, viewOY
    mov  sy, eax

    ; angular step between rays = 2*fov / CONE_RAYS  (at least 1)
    mov  eax, fov
    shl  eax, 1
    xor  edx, edx
    mov  ecx, CONE_RAYS
    div  ecx
    test eax, eax
    jnz  @F
    inc  eax
@@: mov  stepA, eax
    mov  eax, facing
    sub  eax, fov
    mov  ang, eax

    mov  edi, OFFSET coneVerts
    mov  ray, 0
rayLoop:
    ; angle wrapped into 0..359
    mov  eax, ang
    add  eax, 720
    xor  edx, edx
    mov  ecx, 360
    div  ecx
    mov  esi, edx
    INVOKE RayLength, cx1, cy1, esi, range
    mov  len, eax
    ; end point in screen space (REAL4)
    fld  cosTab[esi*4]
    fimul len
    fiadd sx
    fstp curX
    fld  sinTab[esi*4]
    fimul len
    fiadd sy
    fstp curY

    cmp  ray, 0
    je   nextRay
    ; triangle: centre, previous end, current end
    ASSUME edi:PTR SDL_Vertex
    fild sx
    fstp [edi].px
    fild sy
    fstp [edi].py
    mov  eax, coneR
    mov  [edi].cr, al
    mov  eax, coneG
    mov  [edi].cg, al
    mov  eax, coneB
    mov  [edi].cb, al
    mov  eax, coneA
    mov  [edi].ca, al
    add  edi, SIZEOF SDL_Vertex
    fld  prevX
    fstp [edi].px
    fld  prevY
    fstp [edi].py
    mov  eax, coneR
    mov  [edi].cr, al
    mov  eax, coneG
    mov  [edi].cg, al
    mov  eax, coneB
    mov  [edi].cb, al
    mov  [edi].ca, 0
    add  edi, SIZEOF SDL_Vertex
    fld  curX
    fstp [edi].px
    fld  curY
    fstp [edi].py
    mov  eax, coneR
    mov  [edi].cr, al
    mov  eax, coneG
    mov  [edi].cg, al
    mov  eax, coneB
    mov  [edi].cb, al
    mov  [edi].ca, 0
    add  edi, SIZEOF SDL_Vertex
    ASSUME edi:NOTHING
nextRay:
    fld  curX
    fstp prevX
    fld  curY
    fstp prevY
    mov  eax, stepA
    add  ang, eax
    inc  ray
    cmp  ray, CONE_RAYS + 1
    jl   rayLoop

    INVOKE SDL_RenderGeometry, hRenderer, 0, ADDR coneVerts, CONE_RAYS * 3, 0, 0
    ret
DrawCone ENDP

; SetConeColor r, g, b, a
SetConeColor PROC r:DWORD, g:DWORD, b:DWORD, a:DWORD
    mov  eax, r
    mov  coneR, eax
    mov  eax, g
    mov  coneG, eax
    mov  eax, b
    mov  coneB, eax
    mov  eax, a
    mov  coneA, eax
    ret
SetConeColor ENDP

;------------------------------------------------------------------------------
; Guards_DrawCones : torch beams of guards and cameras
;------------------------------------------------------------------------------
Guards_DrawCones PROC USES ebx esi edi
    LOCAL cx1:SDWORD, cy1:SDWORD
    mov  ebx, guardCount
    test ebx, ebx
    jz   cams
    mov  esi, OFFSET guards
gLoop:
    ASSUME esi:PTR GUARD
    mov  eax, [esi].state
    cmp  eax, GS_ALERT
    jne  @F
    INVOKE SetConeColor, 255, 70, 90, 120
    jmp  colored
@@: cmp  eax, GS_PATROL
    je   calm
    cmp  eax, GS_WAIT
    je   calm
    INVOKE SetConeColor, 255, 170, 60, 110
    jmp  colored
calm:
    INVOKE SetConeColor, 255, 225, 140, 95
colored:
    mov  eax, [esi].px
    add  eax, TILE/2
    mov  cx1, eax
    mov  eax, [esi].py
    add  eax, TILE/2
    mov  cy1, eax
    INVOKE DrawCone, cx1, cy1, [esi].angle, GUARD_FOV, GUARD_RANGE
    ASSUME esi:NOTHING
    add  esi, SIZEOF GUARD
    dec  ebx
    jnz  gLoop

cams:
    mov  ebx, cameraCount
    test ebx, ebx
    jz   done
    mov  edi, OFFSET cameras
cLoop:
    ASSUME edi:PTR CAMERA
    cmp  [edi].flash, 0
    jne  camRed
    cmp  [edi].meter, 0
    jne  camRed
    INVOKE SetConeColor, 120, 200, 255, 80
    jmp  camColored
camRed:
    INVOKE SetConeColor, 255, 60, 80, 120
camColored:
    mov  eax, [edi].tx
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    mov  cx1, eax
    mov  eax, [edi].ty
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    mov  cy1, eax
    mov  eax, [edi].angle
    add  eax, 360
    xor  edx, edx
    mov  ecx, 360
    div  ecx
    INVOKE DrawCone, cx1, cy1, edx, CAM_FOV, CAM_RANGE
    ASSUME edi:NOTHING
    add  edi, SIZEOF CAMERA
    dec  ebx
    jnz  cLoop
done:
    ret
Guards_DrawCones ENDP

;------------------------------------------------------------------------------
; Guards_Draw : sprites, "?" / "!" bubbles, cameras, debug paths
;------------------------------------------------------------------------------
Guards_Draw PROC USES ebx esi edi
    LOCAL sx:SDWORD, sy:SDWORD, frame:DWORD, flip:DWORD

    ; ---- cameras ----
    mov  ebx, cameraCount
    test ebx, ebx
    jz   guardsPart
    mov  edi, OFFSET cameras
camLoop:
    ASSUME edi:PTR CAMERA
    mov  eax, [edi].tx
    shl  eax, TILE_SHIFT
    add  eax, viewOX
    mov  sx, eax
    mov  eax, [edi].ty
    shl  eax, TILE_SHIFT
    add  eax, HUD_H
    add  eax, viewOY
    mov  sy, eax
    INVOKE DrawSpriteRot, SPR_CAMERA, sx, sy, [edi].angle
    ; blinking recording light: on for 32 frames out of 64 (TEST bit 5)
    test frameCount, 32
    jz   @F
    mov  eax, sx
    add  eax, 7
    mov  ecx, sy
    add  ecx, 7
    INVOKE FillRect, eax, ecx, 2, 2, COL_RED
@@: ASSUME edi:NOTHING
    add  edi, SIZEOF CAMERA
    dec  ebx
    jnz  camLoop

guardsPart:
    mov  ebx, guardCount
    test ebx, ebx
    jz   done
    mov  esi, OFFSET guards
gLoop:
    ASSUME esi:PTR GUARD
    mov  eax, [esi].px
    add  eax, viewOX
    mov  sx, eax
    mov  eax, [esi].py
    add  eax, HUD_H
    add  eax, viewOY
    mov  sy, eax
    ; walking animation frame = (anim SHR 3) AND 1
    mov  eax, [esi].anim
    shr  eax, 3
    and  eax, 1
    add  eax, SPR_GUARD0
    mov  frame, eax
    ; face left when the angle is between 91 and 269 degrees
    mov  flip, 0
    mov  eax, [esi].angle
    cmp  eax, 90
    jle  @F
    cmp  eax, 270
    jge  @F
    mov  flip, 1
@@: INVOKE DrawSprite, frame, sx, sy, flip

    ; state bubble
    mov  eax, [esi].state
    cmp  eax, GS_ALERT
    jne  notAlert
    mov  eax, sx
    add  eax, 6
    mov  ecx, sy
    sub  ecx, 10
    INVOKE DrawText, ADDR strX, eax, ecx, 1 OR TXT_SHADOW, COL_RED
    jmp  bubbleDone
notAlert:
    cmp  eax, GS_SUSPICIOUS
    je   showQ
    cmp  eax, GS_INVESTIGATE
    je   showQ
    cmp  eax, GS_SEARCH
    jne  bubbleDone
showQ:
    mov  eax, sx
    add  eax, 6
    mov  ecx, sy
    sub  ecx, 10
    INVOKE DrawText, ADDR strQ, eax, ecx, 1 OR TXT_SHADOW, COL_AMBER
bubbleDone:

IF DEBUG_BUILD
    ; F3 debug overlay: show the BFS path of every guard
    cmp  debugOverlay, 0
    je   noDebug
    mov  edi, [esi].pathPos
dbgLoop:
    cmp  edi, [esi].pathLen
    jge  noDebug
    movzx eax, [esi].path[edi*2]
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    shl  edx, TILE_SHIFT
    add  edx, 6
    add  edx, viewOX
    shl  eax, TILE_SHIFT
    add  eax, HUD_H + 6
    add  eax, viewOY
    INVOKE FillRect, edx, eax, 4, 4, 0C0FF4D5Eh
    inc  edi
    jmp  dbgLoop
noDebug:
ENDIF
    ASSUME esi:NOTHING
    add  esi, SIZEOF GUARD
    dec  ebx
    jnz  gLoop
done:
    ret
Guards_Draw ENDP

END
