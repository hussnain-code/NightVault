;==============================================================================
; level.asm  -  level files, the tile map and level validation (DFS)
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Level file (levels\levelN.txt) = 20 lines x 40 characters of map followed by
; keyword lines:
;   NAME  <text>            BRIEF <text>  (up to 4 lines)
;   PAR   <seconds>         DARK  <0..255 ambient darkness>
;   LASER <onFrames> <offFrames>           HACK <rows 1..4>
;   GUARD x,y x,y x,y ...   (first point = start, the rest = patrol route)
;   CAM   x y angle         (security camera on a tile, angle in degrees)
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Level_Load, Level_LoadFile, Level_Clear, Level_TileAt, Level_SetTile
PUBLIC Level_IsSolid, Level_IsOpaque, Level_IsSolidPx, Level_IsOpaquePx
PUBLIC Level_Validate, Level_Draw, Level_LaserRot, Level_CountLoot

FILE_BUF_SIZE   EQU 16384
NAME_MAX        EQU 31

.data
levelMap    BYTE MAP_SIZE DUP(T_WALL)       ; 2-D array [row][col] of tile types
itemMap     BYTE MAP_SIZE DUP(I_NONE)       ; 2-D array of items on the floor

; properties of each tile type  (TF_SOLID / TF_OPAQUE / TF_DOOR)
tileFlags   BYTE 0                          ; T_FLOOR
            BYTE TF_SOLID OR TF_OPAQUE      ; T_WALL
            BYTE 0                          ; T_CARPET
            BYTE TF_SOLID                   ; T_DESK   (you can see over a desk)
            BYTE TF_SOLID                   ; T_PLANT
            BYTE TF_SOLID OR TF_OPAQUE      ; T_SHELF
            BYTE TF_SOLID OR TF_OPAQUE OR TF_DOOR   ; T_DOOR_R
            BYTE TF_SOLID OR TF_OPAQUE OR TF_DOOR   ; T_DOOR_B
            BYTE TF_SOLID OR TF_OPAQUE OR TF_DOOR   ; T_DOOR_Y
            BYTE TF_SOLID OR TF_OPAQUE      ; T_VAULTDOOR
            BYTE 0                          ; T_EXIT
            BYTE 0                          ; T_LOCKER (hide inside)
            BYTE TF_SOLID                   ; T_TERMINAL
            BYTE 0                          ; T_LASER
            BYTE 0                          ; T_OPENDOOR
            BYTE 0                          ; T_VAULTFLOOR

; map characters and what they become (parallel arrays, searched with SCASB)
mapChars    BYTE "#. ,_kpsRBYVEHTL@rby$gDcGC"
MAP_CHAR_COUNT EQU ($ - mapChars)
charTile    BYTE T_WALL, T_FLOOR, T_FLOOR, T_CARPET, T_VAULTFLOOR, T_DESK, T_PLANT, T_SHELF
            BYTE T_DOOR_R, T_DOOR_B, T_DOOR_Y, T_VAULTDOOR, T_EXIT, T_LOCKER, T_TERMINAL
            BYTE T_LASER, T_FLOOR, T_FLOOR, T_FLOOR, T_FLOOR, T_FLOOR, T_VAULTFLOOR
            BYTE T_VAULTFLOOR, T_FLOOR, T_FLOOR, T_WALL
charItem    BYTE I_NONE, I_NONE, I_NONE, I_NONE, I_NONE, I_NONE, I_NONE, I_NONE
            BYTE I_NONE, I_NONE, I_NONE, I_NONE, I_NONE, I_NONE, I_NONE
            BYTE I_NONE, I_NONE, I_KEY_R, I_KEY_B, I_KEY_Y, I_CASH, I_GOLD
            BYTE I_DIAMOND, I_CAN, I_NONE, I_NONE

; keywords of the metadata section
kwName      BYTE "NAME"
kwBrief     BYTE "BRIEF"
kwPar       BYTE "PAR"
kwDark      BYTE "DARK"
kwLaser     BYTE "LASER"
kwHack      BYTE "HACK"
kwGuard     BYTE "GUARD"
kwCam       BYTE "CAM"

levelName   BYTE NAME_MAX+1 DUP(0)
levelBrief  BYTE BRIEF_LINES * BRIEF_LEN DUP(0)     ; 2-D array of strings
briefLines  DWORD 0
parSeconds  DWORD 120
startTX     DWORD 1
startTY     DWORD 1
laserOnT    DWORD 120
laserOffT   DWORD 90
hackRows    DWORD 3
ambientDark DWORD 170
currentLevel DWORD 1
lootInLevel DWORD 0
levelError  BYTE 80 DUP(0)

defName     BYTE "UNNAMED SITE",0
fileName    BYTE "levels\level0.txt",0
FILE_DIGIT  EQU 12
errNoFile   BYTE "Cannot open level file: ",0
errNoPath   BYTE "Level is broken: diamond or exit cannot be reached.",0

fileHandle  DWORD 0
bytesRead   DWORD 0
parsePtr    DWORD 0                         ; current position while parsing
parseEnd    DWORD 0

; DFS validation
dfsStack    WORD MAP_SIZE DUP(?)            ; explicit stack of tile indices
dfsSeen     BYTE MAP_SIZE DUP(?)
reachCount  DWORD 0

.data?
fileBuf     BYTE FILE_BUF_SIZE + 1 DUP(?)

.code
;------------------------------------------------------------------------------
; Level_Clear : default values + empty map
;------------------------------------------------------------------------------
Level_Clear PROC USES edi
    cld
    mov  edi, OFFSET levelMap
    mov  ecx, MAP_SIZE
    mov  al, T_WALL
    rep  stosb
    mov  edi, OFFSET itemMap
    mov  ecx, MAP_SIZE
    mov  al, I_NONE
    rep  stosb
    mov  edi, OFFSET levelBrief
    mov  ecx, BRIEF_LINES * BRIEF_LEN
    xor  eax, eax
    rep  stosb
    INVOKE StrCopy, ADDR levelName, ADDR defName
    mov  briefLines, 0
    mov  parSeconds, 120
    mov  startTX, 1
    mov  startTY, 1
    mov  laserOnT, 120
    mov  laserOffT, 90
    mov  hackRows, 3
    mov  ambientDark, 170
    mov  lootInLevel, 0
    mov  levelError, 0
    INVOKE Guards_Reset
    ret
Level_Clear ENDP

;------------------------------------------------------------------------------
; Level_Load n : load levels\levelN.txt (N = 1..9)
;------------------------------------------------------------------------------
Level_Load PROC n:DWORD
    mov  eax, n
    mov  currentLevel, eax
    add  al, '0'
    mov  fileName[FILE_DIGIT], al
    INVOKE Level_LoadFile, ADDR fileName
    ret
Level_Load ENDP

;------------------------------------------------------------------------------
; Level_LoadFile name -> EAX = 1 ok, 0 error (message in levelError)
;   Uses the Win32 API directly: CreateFile, ReadFile, CloseHandle.
;------------------------------------------------------------------------------
Level_LoadFile PROC USES ebx esi edi fname:PTR BYTE
    INVOKE Level_Clear
    INVOKE CreateFile, fname, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING,\
                       FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    jne  opened
    INVOKE StrCopy, ADDR levelError, ADDR errNoFile
    INVOKE StrCat, ADDR levelError, fname
    xor  eax, eax
    ret
opened:
    mov  fileHandle, eax
    INVOKE ReadFile, fileHandle, ADDR fileBuf, FILE_BUF_SIZE, ADDR bytesRead, 0
    INVOKE CloseHandle, fileHandle
    mov  eax, bytesRead
    mov  fileBuf[eax], 0                    ; zero-terminate
    mov  parsePtr, OFFSET fileBuf
    add  eax, OFFSET fileBuf
    mov  parseEnd, eax

    call ParseMap
    call ParseMeta
    call Level_CountLoot

    INVOKE Level_Validate
    cmp  eax, 3                             ; bit0 = diamond, bit1 = exit
    je   good
    INVOKE StrCopy, ADDR levelError, ADDR errNoPath
    xor  eax, eax
    ret
good:
    mov  eax, 1
    ret
Level_LoadFile ENDP

;------------------------------------------------------------------------------
; ParseMap : read MAP_H lines of MAP_W characters
;------------------------------------------------------------------------------
ParseMap PROC USES ebx esi edi
    LOCAL row:DWORD, col:DWORD
    mov  esi, parsePtr
    mov  row, 0
rowLoop:
    mov  col, 0
colLoop:
    mov  al, [esi]
    cmp  al, 13                             ; line ended early -> wall
    je   shortLine
    cmp  al, 10
    je   shortLine
    test al, al
    je   shortLine
    inc  esi
    jmp  haveChar
shortLine:
    mov  al, '#'
haveChar:
    ; find AL in mapChars with REPNE SCASB -> index of the character
    mov  edi, OFFSET mapChars
    mov  ecx, MAP_CHAR_COUNT
    cld
    repne scasb
    jne  unknown
    mov  ebx, MAP_CHAR_COUNT - 1
    sub  ebx, ecx                           ; ebx = index of the match
    jmp  store
unknown:
    mov  ebx, 1                             ; treat as floor
store:
    mTileIndex edx, col, row
    mov  al, charTile[ebx]
    mov  levelMap[edx], al
    mov  al, charItem[ebx]
    mov  itemMap[edx], al
    cmp  mapChars[ebx], '@'                 ; player start
    jne  @F
    mov  eax, col
    mov  startTX, eax
    mov  eax, row
    mov  startTY, eax
@@: inc  col
    cmp  col, MAP_W
    jl   colLoop
    ; skip the rest of the line including the line feed
skipEol:
    mov  al, [esi]
    test al, al
    jz   nextRow
    inc  esi
    cmp  al, 10
    jne  skipEol
nextRow:
    inc  row
    cmp  row, MAP_H
    jl   rowLoop
    mov  parsePtr, esi
    ret
ParseMap ENDP

;------------------------------------------------------------------------------
; MatchKeyword : does the text at ESI start with the keyword (EDI, ECX bytes)
;   followed by a space?  EAX = 1 yes (ESI moved past it), 0 no.
;   String compare with REPE CMPSB.
;------------------------------------------------------------------------------
MatchKeyword PROC USES ebx
    mov  ebx, esi
    cld
    repe cmpsb
    jne  no
    mov  al, [esi]
    cmp  al, ' '
    je   yes
    cmp  al, 9
    je   yes
no:
    mov  esi, ebx
    xor  eax, eax
    ret
yes:
    mov  eax, 1
    ret
MatchKeyword ENDP

; SkipBlanks : ESI past spaces, tabs and commas
SkipBlanks PROC
@@: mov  al, [esi]
    cmp  al, ' '
    je   skip
    cmp  al, 9
    je   skip
    cmp  al, ','
    je   skip
    ret
skip:
    inc  esi
    jmp  @B
SkipBlanks ENDP

; ParseNum : read an unsigned decimal number at ESI -> EAX (ESI advanced)
;   value = value * 10 + digit
ParseNum PROC USES ebx
    call SkipBlanks
    xor  ebx, ebx
digit:
    movzx eax, BYTE PTR [esi]
    cmp  al, '0'
    jb   done
    cmp  al, '9'
    ja   done
    sub  al, '0'
    imul ebx, ebx, 10
    add  ebx, eax
    inc  esi
    jmp  digit
done:
    mov  eax, ebx
    ret
ParseNum ENDP

; AtLineEnd : ZF=1 / EAX=1 if ESI is at CR, LF or end of text
AtLineEnd PROC
    call SkipBlanks
    mov  al, [esi]
    cmp  al, 13
    je   yes
    cmp  al, 10
    je   yes
    test al, al
    je   yes
    xor  eax, eax
    ret
yes:
    mov  eax, 1
    ret
AtLineEnd ENDP

; CopyRestOfLine : copy text at ESI (after blanks) into EDI, max ECX-1 chars
CopyRestOfLine PROC
    push ecx
    call SkipBlanks
    pop  ecx
    dec  ecx
copy:
    mov  al, [esi]
    cmp  al, 13
    je   done
    cmp  al, 10
    je   done
    test al, al
    je   done
    jecxz skipCh                            ; buffer full: keep reading, stop copying
    mov  [edi], al
    inc  edi
    dec  ecx
skipCh:
    inc  esi
    jmp  copy
done:
    mov  BYTE PTR [edi], 0
    ret
CopyRestOfLine ENDP

;------------------------------------------------------------------------------
; ParseMeta : keyword lines after the map
;------------------------------------------------------------------------------
ParseMeta PROC USES ebx esi edi
    LOCAL gi:DWORD
    mov  esi, parsePtr
lineLoop:
    cmp  BYTE PTR [esi], 0
    je   finished
    call SkipBlanks

    mov  edi, OFFSET kwName
    mov  ecx, SIZEOF kwName
    call MatchKeyword
    test eax, eax
    jz   tryBrief
    mov  edi, OFFSET levelName
    mov  ecx, NAME_MAX + 1
    call CopyRestOfLine
    jmp  nextLine
tryBrief:
    mov  edi, OFFSET kwBrief
    mov  ecx, SIZEOF kwBrief
    call MatchKeyword
    test eax, eax
    jz   tryPar
    mov  eax, briefLines
    cmp  eax, BRIEF_LINES
    jae  nextLine
    imul eax, BRIEF_LEN                     ; row * row size  (2-D string array)
    lea  edi, levelBrief[eax]
    mov  ecx, BRIEF_LEN
    call CopyRestOfLine
    inc  briefLines
    jmp  nextLine
tryPar:
    mov  edi, OFFSET kwPar
    mov  ecx, SIZEOF kwPar
    call MatchKeyword
    test eax, eax
    jz   tryDark
    call ParseNum
    mov  parSeconds, eax
    jmp  nextLine
tryDark:
    mov  edi, OFFSET kwDark
    mov  ecx, SIZEOF kwDark
    call MatchKeyword
    test eax, eax
    jz   tryLaser
    call ParseNum
    mClamp eax, 0, 240
    mov  ambientDark, eax
    jmp  nextLine
tryLaser:
    mov  edi, OFFSET kwLaser
    mov  ecx, SIZEOF kwLaser
    call MatchKeyword
    test eax, eax
    jz   tryHack
    call ParseNum
    mov  laserOnT, eax
    call ParseNum
    mov  laserOffT, eax
    jmp  nextLine
tryHack:
    mov  edi, OFFSET kwHack
    mov  ecx, SIZEOF kwHack
    call MatchKeyword
    test eax, eax
    jz   tryGuard
    call ParseNum
    mClamp eax, 1, 4
    mov  hackRows, eax
    jmp  nextLine
tryGuard:
    mov  edi, OFFSET kwGuard
    mov  ecx, SIZEOF kwGuard
    call MatchKeyword
    test eax, eax
    jz   tryCam
    call ParseNum
    mov  ebx, eax
    call ParseNum
    INVOKE Guards_Add, ebx, eax
    mov  gi, eax
    cmp  eax, -1
    je   nextLine
wpLoop:
    call AtLineEnd
    test eax, eax
    jnz  nextLine
    call ParseNum
    mov  ebx, eax
    call ParseNum
    INVOKE Guards_AddWaypoint, gi, ebx, eax
    jmp  wpLoop
tryCam:
    mov  edi, OFFSET kwCam
    mov  ecx, SIZEOF kwCam
    call MatchKeyword
    test eax, eax
    jz   nextLine
    call ParseNum
    mov  ebx, eax
    call ParseNum
    mov  edi, eax
    call ParseNum
    INVOKE Cameras_Add, ebx, edi, eax

nextLine:                                   ; skip to the start of the next line
    mov  al, [esi]
    test al, al
    jz   finished
    inc  esi
    cmp  al, 10
    jne  nextLine
    jmp  lineLoop
finished:
    ret
ParseMeta ENDP

; Level_CountLoot : total value of all loot in the level (for the results screen)
Level_CountLoot PROC USES esi
    xor  edx, edx
    xor  esi, esi
cl1:
    mov  al, itemMap[esi]
    cmp  al, I_CASH
    jne  @F
    add  edx, 250
@@: cmp  al, I_GOLD
    jne  @F
    add  edx, 1000
@@: inc  esi
    cmp  esi, MAP_SIZE
    jl   cl1
    mov  lootInLevel, edx
    ret
Level_CountLoot ENDP

;------------------------------------------------------------------------------
; Tile queries.  Anything outside the map counts as wall.
;------------------------------------------------------------------------------
Level_TileAt PROC tx:SDWORD, ty:SDWORD
    mov  eax, tx
    cmp  eax, 0
    jl   outside
    cmp  eax, MAP_W
    jge  outside
    mov  eax, ty
    cmp  eax, 0
    jl   outside
    cmp  eax, MAP_H
    jge  outside
    mTileIndex ecx, tx, ty
    movzx eax, levelMap[ecx]
    ret
outside:
    mov  eax, T_WALL
    ret
Level_TileAt ENDP

Level_SetTile PROC tx:SDWORD, ty:SDWORD, t:DWORD
    mTileIndex ecx, tx, ty
    mov  eax, t
    mov  levelMap[ecx], al
    ret
Level_SetTile ENDP

Level_IsSolid PROC tx:SDWORD, ty:SDWORD
    INVOKE Level_TileAt, tx, ty
    movzx eax, tileFlags[eax]
    and  eax, TF_SOLID
    ret
Level_IsSolid ENDP

Level_IsOpaque PROC tx:SDWORD, ty:SDWORD
    INVOKE Level_TileAt, tx, ty
    movzx eax, tileFlags[eax]
    and  eax, TF_OPAQUE
    ret
Level_IsOpaque ENDP

; pixel versions: tile = pixel SAR 4 (arithmetic shift keeps negatives negative)
Level_IsSolidPx PROC px:SDWORD, py:SDWORD
    mov  eax, px
    sar  eax, TILE_SHIFT
    mov  ecx, py
    sar  ecx, TILE_SHIFT
    INVOKE Level_IsSolid, eax, ecx
    ret
Level_IsSolidPx ENDP

Level_IsOpaquePx PROC px:SDWORD, py:SDWORD
    mov  eax, px
    sar  eax, TILE_SHIFT
    mov  ecx, py
    sar  ecx, TILE_SHIFT
    INVOKE Level_IsOpaque, eax, ecx
    ret
Level_IsOpaquePx ENDP

;------------------------------------------------------------------------------
; Level_Validate : depth-first search from the player start using an explicit
; stack.  Doors count as passable (their keycards are in the level).
;   EAX bit0 = diamond reachable, bit1 = exit reachable
;------------------------------------------------------------------------------
Level_Validate PROC USES ebx esi edi
    LOCAL found:DWORD, cx1:DWORD, cy1:DWORD

    mov  edi, OFFSET dfsSeen
    mov  ecx, MAP_SIZE
    xor  eax, eax
    cld
    rep  stosb
    mov  found, 0
    mov  reachCount, 0

    mTileIndex eax, startTX, startTY
    xor  esi, esi                           ; esi = stack pointer (entries)
    mov  dfsStack[esi*2], ax                ; push start
    inc  esi
    mov  dfsSeen[eax], 1

dfsLoop:
    test esi, esi
    jz   dfsDone
    dec  esi
    movzx ebx, dfsStack[esi*2]              ; pop
    inc  reachCount

    cmp  itemMap[ebx], I_DIAMOND
    jne  @F
    or   found, 1
@@: cmp  levelMap[ebx], T_EXIT
    jne  @F
    or   found, 2
@@:
    ; tile coordinates: x = idx mod 40, y = idx / 40
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, MAP_W
    div  ecx
    mov  cy1, eax
    mov  cx1, edx

    ; try the four neighbours
    mov  eax, cx1
    mov  edx, cy1
    dec  eax
    call TryPush
    mov  eax, cx1
    mov  edx, cy1
    inc  eax
    call TryPush
    mov  eax, cx1
    mov  edx, cy1
    dec  edx
    call TryPush
    mov  eax, cx1
    mov  edx, cy1
    inc  edx
    call TryPush
    jmp  dfsLoop

dfsDone:
    mov  eax, found
    ret

; TryPush : EAX = x, EDX = y. Push the tile if walkable and not seen yet.
TryPush:
    cmp  eax, 0
    jl   tpRet
    cmp  eax, MAP_W
    jge  tpRet
    cmp  edx, 0
    jl   tpRet
    cmp  edx, MAP_H
    jge  tpRet
    imul edx, MAP_W
    add  edx, eax                           ; edx = index
    cmp  dfsSeen[edx], 0
    jne  tpRet
    movzx ecx, levelMap[edx]
    cmp  ecx, T_VAULTDOOR
    je   pushIt
    movzx ecx, tileFlags[ecx]
    test ecx, TF_DOOR
    jnz  pushIt
    test ecx, TF_SOLID
    jnz  tpRet
pushIt:
    mov  dfsSeen[edx], 1
    mov  dfsStack[esi*2], dx
    inc  esi
tpRet:
    retn                                    ; plain near return (not the PROC epilogue)
Level_Validate ENDP

;------------------------------------------------------------------------------
; Level_LaserRot tx, ty -> EAX = 0 beam runs left/right, 2 beam runs up/down
;   Horizontal when a neighbour on the left or right is laser or wall.
;------------------------------------------------------------------------------
Level_LaserRot PROC USES ebx tx:SDWORD, ty:SDWORD
    mov  ebx, tx
    dec  ebx
    INVOKE Level_TileAt, ebx, ty
    cmp  eax, T_LASER
    je   horiz
    movzx eax, tileFlags[eax]
    test eax, TF_OPAQUE
    jnz  horiz
    add  ebx, 2
    INVOKE Level_TileAt, ebx, ty
    cmp  eax, T_LASER
    je   horiz
    movzx eax, tileFlags[eax]
    test eax, TF_OPAQUE
    jnz  horiz
    mov  eax, 2
    ret
horiz:
    xor  eax, eax
    ret
Level_LaserRot ENDP

;------------------------------------------------------------------------------
; Level_Draw : draw every tile of the map
;------------------------------------------------------------------------------
Level_Draw PROC USES ebx esi edi
    LOCAL tx:SDWORD, ty:SDWORD, sx:SDWORD, sy:SDWORD, t:DWORD, rot:DWORD

    mov  ty, 0
rowLoop:
    mov  tx, 0
colLoop:
    mTileIndex ebx, tx, ty
    movzx eax, levelMap[ebx]
    mov  t, eax
    mov  eax, tx
    shl  eax, TILE_SHIFT
    add  eax, viewOX
    mov  sx, eax
    mov  eax, ty
    shl  eax, TILE_SHIFT
    add  eax, HUD_H
    add  eax, viewOY
    mov  sy, eax

    ; doors are rotated 90 degrees when the wall runs up/down
    mov  rot, 0
    mov  eax, ty
    dec  eax
    INVOKE Level_IsOpaque, tx, eax
    test eax, eax
    jz   @F
    mov  rot, 2
@@:
    mov  eax, t
    cmp  eax, T_WALL
    jne  notWall
    ; wall: show the brick face when the tile below is not a wall
    mov  eax, ty
    inc  eax
    INVOKE Level_TileAt, tx, eax
    mov  ecx, SPR_WALLTOP
    mov  edx, SPR_WALLFACE
    cmp  eax, T_WALL
    cmovne ecx, edx                         ; CMOVcc picks the sprite
    INVOKE DrawSprite, ecx, sx, sy, 0
    jmp  nextTile
notWall:
    cmp  eax, T_SHELF
    jne  @F
    INVOKE DrawSprite, SPR_SHELF, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_CARPET
    jne  @F
    INVOKE DrawSprite, SPR_CARPET, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_VAULTFLOOR
    jne  @F
    INVOKE DrawSprite, SPR_VAULTFLOOR, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_VAULTDOOR
    jne  @F
    INVOKE DrawSprite, SPR_VAULTDOOR, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_EXIT
    jne  @F
    INVOKE DrawSprite, SPR_EXIT, sx, sy, 0
    jmp  nextTile
@@:
    ; everything else stands on a floor tile (checkerboard of two floors)
    mov  eax, tx
    add  eax, ty
    and  eax, 1
    add  eax, SPR_FLOOR
    INVOKE DrawSprite, eax, sx, sy, 0
    mov  eax, t
    cmp  eax, T_DESK
    jne  @F
    INVOKE DrawSprite, SPR_DESK, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_PLANT
    jne  @F
    INVOKE DrawSprite, SPR_PLANT, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_LOCKER
    jne  @F
    mov  eax, SPR_LOCKER
    mov  ecx, SPR_LOCKERHIDE
    cmp  plHidden, 0
    je   lk
    cmp  ebx, plTile
    cmove eax, ecx                          ; the locker the player hides in
lk: INVOKE DrawSprite, eax, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_TERMINAL
    jne  @F
    INVOKE DrawSprite, SPR_TERMINAL, sx, sy, 0
    jmp  nextTile
@@: cmp  eax, T_LASER
    jne  @F
    INVOKE Level_LaserRot, tx, ty
    INVOKE DrawSprite, SPR_EMITTER, sx, sy, eax
    jmp  nextTile
@@: cmp  eax, T_OPENDOOR
    jne  @F
    INVOKE DrawSprite, SPR_DOOROPEN, sx, sy, rot   ; frame posts against the walls
    jmp  nextTile
@@: cmp  eax, T_DOOR_R
    jb   nextTile
    cmp  eax, T_DOOR_Y
    ja   nextTile
    ; locked door + coloured lock light
    INVOKE DrawSprite, SPR_DOOR, sx, sy, rot
    mov  eax, t
    mov  ecx, COL_RED
    cmp  eax, T_DOOR_B
    jne  @F
    mov  ecx, COL_BLUE
@@: cmp  eax, T_DOOR_Y
    jne  @F
    mov  ecx, COL_GOLD
@@: mov  eax, sx
    add  eax, 6
    mov  edx, sy
    add  edx, 6
    INVOKE FillRect, eax, edx, 4, 4, ecx

nextTile:
    inc  tx
    cmp  tx, MAP_W
    jl   colLoop
    inc  ty
    cmp  ty, MAP_H
    jl   rowLoop
    ret
Level_Draw ENDP

END
