;==============================================================================
; launcher.asm  -  text-mode launcher that runs before the game window opens
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Pure Irvine32 / Win32 console code:
;   * boot animation (Delay), block-letter logo
;   * menu driven by ReadConsoleInput (arrow keys, ENTER, number keys)
;   * hall of fame printed as a table
;   * LEVEL INSPECTOR: loads a level file, prints the map in colour with
;     SetConsoleCursorPosition and checks it with Level_Validate (DFS)
;   * ReadKey polling loop for "press any key"
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Launcher_Run

OPT_COUNT   EQU 5
OPT_W       EQU 32
VK_UP_K     EQU 26h
VK_DOWN_K   EQU 28h
VK_RETURN_K EQU 0Dh
VK_ESCAPE_K EQU 1Bh

SetConsoleOutputCP PROTO :DWORD

mRow MACRO rowW, text
    LOCAL s
s   BYTE text
    BYTE rowW - ($ - s) DUP(0)
ENDM

.data
hIn         DWORD 0
hCon        DWORD 0
cpos        COORD <0, 0>
inRec       INPUT_RECORD <>
nRead       DWORD 0
sel         DWORD 0
booted      DWORD 0
cursorInfo  CONSOLE_CURSOR_INFO <1, 0>

banner0     BYTE "X   X XXX  XXX  X   X XXXXX    X   X  XXX  X   X X     XXXXX",0
banner1     BYTE "XX  X  X  X     X   X   X      X   X X   X X   X X       X  ",0
banner2     BYTE "X X X  X  X XXX XXXXX   X      X   X XXXXX X   X X       X  ",0
banner3     BYTE "X  XX  X  X   X X   X   X       X X  X   X X   X X       X  ",0
banner4     BYTE "X   X XXX  XXX  X   X   X        X   X   X  XXX  XXXXX   X  ",0
bannerTab   DWORD banner0, banner1, banner2, banner3, banner4
bannerCol   DWORD lightCyan, lightCyan, cyan, cyan, blue

options     LABEL BYTE                      ; 2-D string array
    mRow OPT_W, "1  PLAY NIGHT VAULT"
    mRow OPT_W, "2  HALL OF FAME"
    mRow OPT_W, "3  LEVEL INSPECTOR (DFS CHECK)"
    mRow OPT_W, "4  CONTROLS"
    mRow OPT_W, "5  EXIT"

sTitle      BYTE "NIGHT VAULT - Launcher",0
sSub        BYTE "a stealth heist written in 32-bit x86 assembly",0
sBoot       BYTE "booting engine ",0
sBootItems  BYTE "[ sprites ] [ font ] [ lightmap ] [ audio synth ] [ guard AI ]",0
sReady      BYTE "READY",0
sHelpLine   BYTE "UP/DOWN + ENTER  or press 1-5",0
sCredit     BYTE "COAL Lab Project  |  MASM32 + Irvine32 + SDL2  |  Bahria University",0
sAnyKey     BYTE "press any key to return...",0
sLaunch     BYTE "Opening the game window ",0
sNoScores   BYTE "No heists recorded yet. Go steal something!",0
sScoreHead  BYTE "RANK  NAME          LEVEL  STARS   SCORE",0
sScoreLine  BYTE "----------------------------------------",0
sHOF        BYTE "H A L L   O F   F A M E",0
sStarOn     BYTE "*",0
sStarOff    BYTE ".",0
sRnd        BYTE "RND",0
sAskLevel   BYTE "Inspect which level? (1-4, ESC = back) ",0
sLoadFail   BYTE "Could not load the level: ",0
sValid      BYTE "DFS VALIDATION:",0
sDiaOK      BYTE "diamond reachable",0
sDiaBad     BYTE "DIAMOND UNREACHABLE",0
sExitOK     BYTE "exit reachable",0
sExitBad    BYTE "EXIT UNREACHABLE",0
sGuardsN    BYTE "guards: ",0
sCamsN      BYTE "   cameras: ",0
sLootN      BYTE "   loot: $",0
sParN       BYTE "   par: ",0
sSep        BYTE "   ",0
timeStr     BYTE 16 DUP(0)

; level inspector: character and colour of every tile type
tileChars   BYTE '.', 0DBh, ',', 'D', 'p', 'S', 'R', 'B', 'Y', 'V', 'E', 'L', 'T', '-', '/', '_'
tileColors  BYTE gray, lightGray, magenta, brown, green, brown, lightRed, lightBlue
            BYTE yellow, white, lightGreen, cyan, lightCyan, lightRed, gray, blue
itemChars   BYTE ' ', 'r', 'b', 'y', '$', 'g', 04h, 'c'
itemColors  BYTE 0, lightRed, lightBlue, yellow, yellow, yellow, white, lightGray

ctlLines    DWORD c0, c1, c2, c3, c4, c5, c6, c7, c8, c9
c0  BYTE "WASD / ARROW KEYS ....... move",0
c1  BYTE "SHIFT ................... sneak (no footstep noise)",0
c2  BYTE "E ....................... hide in locker / hack terminal",0
c3  BYTE "Q ....................... throw a can (distracts guards)",0
c4  BYTE "P / ESC ................. pause",0
c5  BYTE "M ....................... mute",0
c6  BYTE "F3 ...................... debug overlay (BFS paths)",0
c7  BYTE "F12 ..................... screenshot",0
c8  BYTE "GOAL: keycards -> terminal hack -> vault -> diamond -> exit",0
c9  BYTE "Never be seen and beat the par time for 3 stars.",0

.code
;------------------------------------------------------------------------------
; Goto col,row via SetConsoleCursorPosition
;------------------------------------------------------------------------------
GotoCR PROC col:DWORD, row:DWORD
    mov  eax, col
    mov  cpos.X, ax
    mov  eax, row
    mov  cpos.Y, ax
    INVOKE SetConsoleCursorPosition, hCon, cpos
    ret
GotoCR ENDP

PutStr PROC col:DWORD, row:DWORD, pText:PTR BYTE, clr:DWORD
    INVOKE GotoCR, col, row
    mov  eax, clr
    call SetTextColor
    mov  edx, pText
    call WriteString
    ret
PutStr ENDP

; PutBanner row : block-letter logo, 'X' becomes a solid block (0DBh)
PutBanner PROC USES ebx esi row:DWORD
    xor  ebx, ebx
lineLoop:
    mov  eax, row
    add  eax, ebx
    INVOKE GotoCR, 10, eax
    mov  eax, bannerCol[ebx*4]
    call SetTextColor
    mov  esi, bannerTab[ebx*4]
charLoop:
    lodsb
    test al, al
    jz   nextLine
    cmp  al, 'X'
    jne  @F
    mov  al, 0DBh
@@: call WriteChar
    jmp  charLoop
nextLine:
    inc  ebx
    cmp  ebx, 5
    jb   lineLoop
    ret
PutBanner ENDP

;------------------------------------------------------------------------------
; WaitKey -> EAX = virtual key code of the next key press (ReadConsoleInput)
;------------------------------------------------------------------------------
WaitKey PROC
again:
    INVOKE ReadConsoleInput, hIn, ADDR inRec, 1, ADDR nRead
    cmp  nRead, 0
    je   again
    cmp  inRec.EventType, KEY_EVENT
    jne  again
    cmp  inRec.Event.bKeyDown, 0
    je   again                              ; ignore key releases
    movzx eax, inRec.Event.wVirtualKeyCode
    ret
WaitKey ENDP

; AnyKey : polling loop with Irvine ReadKey + Delay
AnyKey PROC
    INVOKE PutStr, 2, 28, ADDR sAnyKey, gray
    INVOKE FlushConsoleInputBuffer, hIn
poll:
    mov  eax, 15
    call Delay
    call ReadKey                            ; ZF = 1 when no key is waiting
    jz   poll
    ret
AnyKey ENDP

;------------------------------------------------------------------------------
; Boot animation (only the first time)
;------------------------------------------------------------------------------
Boot PROC USES ebx
    call Clrscr
    INVOKE PutBanner, 3
    INVOKE PutStr, 17, 9, ADDR sSub, gray
    INVOKE PutStr, 8, 12, ADDR sBoot, lightGray
    mov  ebx, 30
dots:
    mov  eax, lightGreen
    call SetTextColor
    mov  al, 0B2h                           ; progress block
    call WriteChar
    mov  eax, 18
    call Delay
    dec  ebx
    jnz  dots
    INVOKE PutStr, 55, 12, ADDR sReady, lightGreen
    INVOKE PutStr, 8, 14, ADDR sBootItems, green
    mov  eax, 350
    call Delay
    ret
Boot ENDP

;------------------------------------------------------------------------------
; DrawMenu
;------------------------------------------------------------------------------
DrawMenu PROC USES ebx esi edi
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE PutBanner, 2
    INVOKE PutStr, 17, 8, ADDR sSub, gray
    xor  ebx, ebx
optLoop:
    mov  esi, ebx
    shl  esi, 5                             ; row * OPT_W (32)
    add  esi, OFFSET options
    lea  edi, [ebx*2 + 11]                  ; screen row
    mov  eax, lightGray
    cmp  ebx, sel
    jne  @F
    mov  eax, black + (lightCyan * 16)      ; highlighted
@@: push eax
    INVOKE GotoCR, 24, edi
    pop  eax
    call SetTextColor
    mov  al, ' '
    call WriteChar
    mov  edx, esi
    call WriteString
    ; pad the highlight bar to a fixed width
    INVOKE Str_length, esi
    mov  ecx, OPT_W
    sub  ecx, eax
pad:
    push ecx
    mov  al, ' '
    call WriteChar
    pop  ecx
    loop pad
    inc  ebx
    cmp  ebx, OPT_COUNT
    jb   optLoop
    INVOKE PutStr, 25, 23, ADDR sHelpLine, gray
    INVOKE PutStr, 6, 26, ADDR sCredit, blue
    ret
DrawMenu ENDP

;------------------------------------------------------------------------------
; Hall of fame table
;------------------------------------------------------------------------------
ShowScores PROC USES ebx esi edi
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE Scores_Load
    INVOKE PutStr, 28, 2, ADDR sHOF, yellow
    INVOKE PutStr, 20, 5, ADDR sScoreHead, cyan
    INVOKE PutStr, 20, 6, ADDR sScoreLine, gray
    cmp  hiCount, 0
    jne  @F
    INVOKE PutStr, 18, 8, ADDR sNoScores, lightGray
    jmp  done
@@: xor  ebx, ebx
    mov  esi, OFFSET hiScores
rowLoop:
    cmp  ebx, hiCount
    jae  done
    lea  edi, [ebx + 7]
    INVOKE GotoCR, 21, edi
    mov  eax, white
    test ebx, ebx
    jnz  @F
    mov  eax, yellow
@@: call SetTextColor
    lea  eax, [ebx + 1]
    call WriteDec
    ASSUME esi:PTR HISCORE
    INVOKE GotoCR, 26, edi
    lea  edx, [esi].pname
    call WriteString
    INVOKE GotoCR, 40, edi
    mov  eax, [esi].level
    cmp  eax, LEVEL_RANDOM
    jne  @F
    mov  edx, OFFSET sRnd
    call WriteString
    jmp  stars
@@: call WriteDec
stars:
    INVOKE GotoCR, 47, edi
    mov  eax, yellow
    call SetTextColor
    xor  ecx, ecx
starLoop:
    mov  edx, OFFSET sStarOff
    cmp  ecx, [esi].stars
    jae  @F
    mov  edx, OFFSET sStarOn
@@: push ecx
    call WriteString
    pop  ecx
    inc  ecx
    cmp  ecx, 3
    jb   starLoop
    INVOKE GotoCR, 54, edi
    mov  eax, lightCyan
    call SetTextColor
    mov  eax, [esi].score
    call WriteDec
    ASSUME esi:NOTHING
    add  esi, SIZEOF HISCORE
    inc  ebx
    jmp  rowLoop
done:
    call AnyKey
    ret
ShowScores ENDP

;------------------------------------------------------------------------------
; Level inspector : colour map + DFS reachability check
;------------------------------------------------------------------------------
Inspect PROC USES ebx esi edi
    LOCAL tx:DWORD, ty:DWORD, n:DWORD, result:DWORD
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE PutStr, 2, 1, ADDR sAskLevel, lightCyan
ask:
    call WaitKey
    cmp  eax, VK_ESCAPE_K
    je   quit
    sub  eax, '1'
    cmp  eax, NUM_LEVELS - 1
    ja   ask                                ; unsigned compare = range check
    inc  eax
    mov  n, eax
    call WriteDec
    INVOKE Level_Load, n
    test eax, eax
    jnz  loaded
    INVOKE PutStr, 2, 3, ADDR sLoadFail, lightRed
    mov  edx, OFFSET levelError
    call WriteString
    jmp  wait1

loaded:
    call Clrscr
    INVOKE PutStr, 2, 0, ADDR levelName, yellow
    ; ---- map, two console columns per tile ----
    xor  esi, esi
    mov  ty, 0
rowLoop:
    mov  eax, ty
    add  eax, 2
    INVOKE GotoCR, 0, eax
    mov  tx, 0
colLoop:
    movzx eax, itemMap[esi]
    test eax, eax
    jz   plainTile
    movzx ebx, itemChars[eax]
    movzx eax, itemColors[eax]
    jmp  putTile
plainTile:
    movzx eax, levelMap[esi]
    movzx ebx, tileChars[eax]
    movzx eax, tileColors[eax]
putTile:
    call SetTextColor
    mov  eax, ebx
    call WriteChar
    cmp  bl, 0DBh                           ; walls are 2 blocks wide
    je   @F
    mov  al, ' '
@@: call WriteChar
    inc  esi
    inc  tx
    cmp  tx, MAP_W
    jb   colLoop
    inc  ty
    cmp  ty, MAP_H
    jb   rowLoop

    ; ---- start, guards and cameras on top ----
    mov  eax, startTX
    shl  eax, 1
    mov  ecx, startTY
    add  ecx, 2
    INVOKE GotoCR, eax, ecx
    mov  eax, lightCyan
    call SetTextColor
    mov  al, '@'
    call WriteChar
    xor  ebx, ebx
    mov  esi, OFFSET guards
gLoop:
    cmp  ebx, guardCount
    jae  cams
    ASSUME esi:PTR GUARD
    mov  eax, [esi].px
    sar  eax, TILE_SHIFT - 1                ; tile * 2 columns
    mov  ecx, [esi].py
    sar  ecx, TILE_SHIFT
    add  ecx, 2
    ASSUME esi:NOTHING
    INVOKE GotoCR, eax, ecx
    mov  eax, white + (red * 16)
    call SetTextColor
    mov  al, 'G'
    call WriteChar
    add  esi, SIZEOF GUARD
    inc  ebx
    jmp  gLoop
cams:
    xor  ebx, ebx
    mov  esi, OFFSET cameras
cLoop:
    cmp  ebx, cameraCount
    jae  validate
    ASSUME esi:PTR CAMERA
    mov  eax, [esi].tx
    shl  eax, 1
    mov  ecx, [esi].ty
    add  ecx, 2
    ASSUME esi:NOTHING
    INVOKE GotoCR, eax, ecx
    mov  eax, lightMagenta
    call SetTextColor
    mov  al, 'C'
    call WriteChar
    add  esi, SIZEOF CAMERA
    inc  ebx
    jmp  cLoop

validate:
    ; ---- DFS check: bit 0 = diamond reachable, bit 1 = exit reachable ----
    INVOKE Level_Validate
    mov  result, eax
    INVOKE PutStr, 2, 23, ADDR sValid, white
    mov  edx, OFFSET sDiaOK
    mov  eax, lightGreen
    bt   result, 0
    jc   @F
    mov  edx, OFFSET sDiaBad
    mov  eax, lightRed
@@: INVOKE PutStr, 18, 23, edx, eax
    mov  edx, OFFSET sExitOK
    mov  eax, lightGreen
    bt   result, 1
    jc   @F
    mov  edx, OFFSET sExitBad
    mov  eax, lightRed
@@: INVOKE PutStr, 40, 23, edx, eax
    INVOKE PutStr, 2, 25, ADDR sGuardsN, lightGray
    mov  eax, guardCount
    call WriteDec
    mov  edx, OFFSET sCamsN
    call WriteString
    mov  eax, cameraCount
    call WriteDec
    mov  edx, OFFSET sLootN
    call WriteString
    mov  eax, lootInLevel
    call WriteDec
    mov  edx, OFFSET sParN
    call WriteString
    mov  eax, parSeconds
    imul eax, FPS
    INVOKE TimeToStr, eax, ADDR timeStr
    mov  edx, OFFSET timeStr
    call WriteString
wait1:
    call AnyKey
quit:
    ret
Inspect ENDP

;------------------------------------------------------------------------------
; Controls page
;------------------------------------------------------------------------------
ShowControls PROC USES ebx
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE PutBanner, 1
    xor  ebx, ebx
lineLoop:
    lea  eax, [ebx + 9]
    mov  edx, lightGray
    cmp  ebx, 8
    jb   @F
    add  eax, 1
    mov  edx, yellow
@@: INVOKE PutStr, 10, eax, ctlLines[ebx*4], edx
    inc  ebx
    cmp  ebx, 10
    jb   lineLoop
    call AnyKey
    ret
ShowControls ENDP

;==============================================================================
; Launcher_Run -> EAX = 1 to start the game, 0 to exit the program
;==============================================================================
Launcher_Run PROC
    INVOKE GetStdHandle, STD_INPUT_HANDLE
    mov  hIn, eax
    INVOKE GetStdHandle, STD_OUTPUT_HANDLE
    mov  hCon, eax
    INVOKE SetConsoleOutputCP, 437          ; block characters
    INVOKE SetConsoleTitle, ADDR sTitle
    INVOKE SetConsoleCursorInfo, hCon, ADDR cursorInfo
    cmp  booted, 0
    jne  menu
    mov  booted, 1
    call Boot
menu:
    call DrawMenu
    INVOKE FlushConsoleInputBuffer, hIn
keyLoop:
    call WaitKey
    cmp  eax, VK_UP_K
    jne  @F
    dec  sel
    jns  menu
    mov  sel, OPT_COUNT - 1
    jmp  menu
@@: cmp  eax, VK_DOWN_K
    jne  @F
    inc  sel
    cmp  sel, OPT_COUNT
    jb   menu
    mov  sel, 0
    jmp  menu
@@: cmp  eax, VK_ESCAPE_K
    jne  @F
    mov  sel, OPT_COUNT - 1
    jmp  choose
@@: cmp  eax, VK_RETURN_K
    je   choose
    sub  eax, '1'                           ; number keys 1..5
    cmp  eax, OPT_COUNT - 1
    ja   keyLoop
    mov  sel, eax
choose:
    mov  eax, sel
    cmp  eax, 0
    jne  @F
    INVOKE PutStr, 24, 23, ADDR sLaunch, lightGreen
    mov  eax, 250
    call Delay
    mov  eax, 1
    ret
@@: cmp  eax, 1
    jne  @F
    call ShowScores
    jmp  menu
@@: cmp  eax, 2
    jne  @F
    call Inspect
    jmp  menu
@@: cmp  eax, 3
    jne  @F
    call ShowControls
    jmp  menu
@@: mov  eax, lightGray
    call SetTextColor
    call Clrscr
    xor  eax, eax
    ret
Launcher_Run ENDP

END
