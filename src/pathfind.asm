;==============================================================================
; pathfind.asm  -  BFS shortest paths for guards + recursive noise flood fill
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; BFS (breadth-first search) with an explicit QUEUE finds the shortest walking
; route between two tiles.  The route is rebuilt from the parent array by
; walking backwards from the goal and PUSHing every tile on the CPU stack -
; POPping them afterwards gives the route in the right order.
;
; Noise spreads with a recursive FLOOD FILL: every step away from the source
; makes the sound one point weaker, walls stop it completely.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC BFS_FindPath, Noise_Emit

NO_PARENT   EQU 0FFFFh

.data
bfsParent   WORD MAP_SIZE DUP(?)            ; parent tile of every visited tile
bfsQueue    WORD MAP_SIZE DUP(?)            ; FIFO queue of tile indices
noiseMap    BYTE MAP_SIZE DUP(0)            ; loudness of the last noise per tile
bfsCalls    DWORD 0                         ; statistics for the dev console

.code
;------------------------------------------------------------------------------
; BFS_FindPath start, goal, path, maxLen
;   -> EAX = number of steps written to path (first step ... goal)
;      EAX = 0  if start == goal,  EAX = -1 if the goal cannot be reached
;------------------------------------------------------------------------------
BFS_FindPath PROC USES ebx esi edi start:DWORD, goal:DWORD, path:PTR WORD, maxLen:DWORD
    LOCAL head:DWORD, tail:DWORD, cur:DWORD, cx1:DWORD, cy1:DWORD, steps:DWORD

    inc  bfsCalls
    mov  eax, start
    cmp  eax, goal
    jne  @F
    xor  eax, eax
    ret
@@:
    ; parent[] = NO_PARENT for every tile (REP STOSW)
    mov  edi, OFFSET bfsParent
    mov  ecx, MAP_SIZE
    mov  ax, NO_PARENT
    cld
    rep  stosw

    mov  eax, start
    mov  bfsParent[eax*2], ax               ; start is its own parent
    mov  bfsQueue[0], ax                    ; enqueue start
    mov  head, 0
    mov  tail, 1

bfsLoop:
    mov  eax, head
    cmp  eax, tail
    jge  bfsEnd                             ; queue empty
    movzx ebx, bfsQueue[eax*2]              ; dequeue
    inc  head
    mov  cur, ebx
    cmp  ebx, goal
    je   bfsEnd

    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx                                ; EAX = y, EDX = x
    mov  cy1, eax
    mov  cx1, edx

    ; left
    cmp  cx1, 0
    je   @F
    mov  esi, cur
    dec  esi
    call Visit
@@: ; right
    cmp  cx1, MAP_W - 1
    je   @F
    mov  esi, cur
    inc  esi
    call Visit
@@: ; up
    cmp  cy1, 0
    je   @F
    mov  esi, cur
    sub  esi, MAP_W
    call Visit
@@: ; down
    cmp  cy1, MAP_H - 1
    je   @F
    mov  esi, cur
    add  esi, MAP_W
    call Visit
@@: jmp  bfsLoop

bfsEnd:
    mov  eax, goal
    cmp  bfsParent[eax*2], NO_PARENT
    jne  found
    mov  eax, -1
    ret

found:
    ; walk back goal -> start, pushing every tile on the stack
    mov  ebx, goal
    mov  steps, 0
backLoop:
    cmp  ebx, start
    je   backDone
    push ebx
    inc  steps
    movzx ebx, bfsParent[ebx*2]
    jmp  backLoop
backDone:
    ; pop them in forward order into the caller's path (max maxLen)
    mov  edi, path
    mov  ecx, steps
    xor  edx, edx                           ; written count
popLoop:
    jecxz popDone
    pop  eax
    cmp  edx, maxLen
    jae  @F                                 ; path buffer full: just discard
    mov  [edi + edx*2], ax
    inc  edx
@@: dec  ecx
    jmp  popLoop
popDone:
    mov  eax, edx
    ret

;------------------------------------------------------------------------------
; Visit (internal) : ESI = neighbour tile. Enqueue if new and walkable.
;------------------------------------------------------------------------------
Visit:
    cmp  bfsParent[esi*2], NO_PARENT
    jne  vRet
    movzx eax, levelMap[esi]
    test tileFlags[eax], TF_SOLID
    jnz  vRet
    mov  eax, cur
    mov  bfsParent[esi*2], ax
    mov  eax, tail
    mov  bfsQueue[eax*2], si
    inc  tail
vRet:
    retn
BFS_FindPath ENDP

;------------------------------------------------------------------------------
; NoiseFill tx, ty, strength : recursive flood fill of loudness
;------------------------------------------------------------------------------
NoiseFill PROC USES ebx tx:SDWORD, ty:SDWORD, strength:DWORD
    cmp  strength, 0
    je   done
    mov  eax, tx
    cmp  eax, 0
    jl   done
    cmp  eax, MAP_W
    jge  done
    mov  eax, ty
    cmp  eax, 0
    jl   done
    cmp  eax, MAP_H
    jge  done
    mTileIndex ebx, tx, ty
    movzx eax, noiseMap[ebx]
    cmp  eax, strength
    jae  done                               ; already as loud (or louder) here
    movzx eax, levelMap[ebx]
    test tileFlags[eax], TF_OPAQUE
    jnz  done                               ; walls and closed doors stop sound
    mov  eax, strength
    mov  noiseMap[ebx], al
    dec  strength
    ; recurse into the four neighbours
    mov  eax, tx
    dec  eax
    INVOKE NoiseFill, eax, ty, strength
    mov  eax, tx
    inc  eax
    INVOKE NoiseFill, eax, ty, strength
    mov  eax, ty
    dec  eax
    INVOKE NoiseFill, tx, eax, strength
    mov  eax, ty
    inc  eax
    INVOKE NoiseFill, tx, eax, strength
done:
    ret
NoiseFill ENDP

;------------------------------------------------------------------------------
; Noise_Emit tx, ty, strength : make a noise, show a ring, alert listeners
;------------------------------------------------------------------------------
Noise_Emit PROC USES edi tx:DWORD, ty:DWORD, strength:DWORD
    mov  edi, OFFSET noiseMap
    mov  ecx, MAP_SIZE
    xor  eax, eax
    cld
    rep  stosb
    INVOKE NoiseFill, tx, ty, strength

    ; visual ring centred on the tile, radius = strength tiles
    mov  eax, tx
    shl  eax, TILE_SHIFT
    add  eax, TILE / 2
    mov  ecx, ty
    shl  ecx, TILE_SHIFT
    add  ecx, TILE / 2
    mov  edx, strength
    shl  edx, TILE_SHIFT
    INVOKE World_AddRing, eax, ecx, edx, COL_CYAN

    mTileIndex eax, tx, ty
    INVOKE Guards_HearNoise, eax
    ret
Noise_Emit ENDP

END
