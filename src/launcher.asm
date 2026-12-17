;==============================================================================
; launcher.asm  -  text-mode launcher that runs before the game window opens
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Pure Irvine32 / Win32 console code:
;   * every page sits in an 84 x 28 double-line frame that is centred in the
;     console window (GetConsoleScreenBufferInfo) and redrawn on resize
;   * boot screen with a progress bar and subsystem check list (Delay)
;   * block-letter logo with a drop shadow, a status panel, and a night
;     skyline generated with Irvine's RandomRange
;   * menu driven by ReadConsoleInput (arrow keys, ENTER, number keys);
;     moving the selection only redraws the menu rows (no flicker)
;   * hall of fame table with medal colours and right-aligned scores
;   * LEVEL INSPECTOR: loads a level file, prints the map in colour with
;     SetConsoleCursorPosition and checks it with Level_Validate (DFS)
;   * ReadKey polling loop for "press any key"
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Launcher_Run

BOX_W       EQU 84                  ; layout frame, in console cells
BOX_H       EQU 28
SEP_ROW     EQU 25                  ; thin line above the status bar
BAR_ROW     EQU 26                  ; status bar
LOGO_COL    EQU 12
MENU_ROW    EQU 10
DESC_ROW    EQU 20
SKY_ROW     EQU 21
SKY_W       EQU BOX_W - 2
SKY_H       EQU 4

OPT_COUNT   EQU 5
OPT_W       EQU 32                  ; widths of the 2-D string arrays
DESC_W      EQU 64
BOOT_W      EQU 24
KEY_W       EQU 20
FLOW_W      EQU 16
LABEL_W     EQU 12

VK_UP_K     EQU 26h
VK_DOWN_K   EQU 28h
VK_RETURN_K EQU 0Dh
VK_ESCAPE_K EQU 1Bh

FRAME_CLR   EQU blue
CAP_CLR     EQU black + (lightGray * 16)    ; key caps
SEL_CLR     EQU black + (lightCyan * 16)    ; selected menu bar
HEAD_CLR    EQU black + (cyan * 16)         ; table header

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
conMode     DWORD 0
csbi        CONSOLE_SCREEN_BUFFER_INFO <>
originX     DWORD 0                         ; top-left cell of the frame
originY     DWORD 0
sel         DWORD 0
booted      DWORD 0
cursorInfo  CONSOLE_CURSOR_INFO <1, 0>
numBuf      BYTE "00",0
capBuf      BYTE " 1 ",0

banner0     BYTE "X   X XXX  XXX  X   X XXXXX    X   X  XXX  X   X X     XXXXX",0
banner1     BYTE "XX  X  X  X     X   X   X      X   X X   X X   X X       X  ",0
banner2     BYTE "X X X  X  X XXX XXXXX   X      X   X XXXXX X   X X       X  ",0
banner3     BYTE "X  XX  X  X   X X   X   X       X X  X   X X   X X       X  ",0
banner4     BYTE "X   X XXX  XXX  X   X   X        X   X   X  XXX  XXXXX   X  ",0
bannerTab   DWORD banner0, banner1, banner2, banner3, banner4
bannerCol   DWORD white, lightCyan, lightCyan, cyan, cyan

options     LABEL BYTE                      ; 2-D string arrays
    mRow OPT_W, "PLAY NIGHT VAULT"
    mRow OPT_W, "HALL OF FAME"
    mRow OPT_W, "LEVEL INSPECTOR"
    mRow OPT_W, "CONTROLS"
    mRow OPT_W, "EXIT"
optDesc     LABEL BYTE
    mRow DESC_W, "Open the game window and start a heist."
    mRow DESC_W, "The ten best heists, sorted with QuickSort."
    mRow DESC_W, "Draw a level map and check it with a depth-first search."
    mRow DESC_W, "Keys, the goal of every heist and how scoring works."
    mRow DESC_W, "Close NIGHT VAULT."
bootNames   LABEL BYTE
    mRow BOOT_W, "sprite atlas"
    mRow BOOT_W, "pixel font"
    mRow BOOT_W, "light map"
    mRow BOOT_W, "audio synthesiser"
    mRow BOOT_W, "guard AI and BFS"
    mRow BOOT_W, "level files"
panelLabels LABEL BYTE
    mRow LABEL_W, "LEVELS"
    mRow LABEL_W, "UNLOCKED"
    mRow LABEL_W, "BEST SCORE"
    mRow LABEL_W, "TOP THIEF"
    mRow LABEL_W, "RENDERER"
    mRow LABEL_W, "FRAME RATE"
    mRow LABEL_W, "SOURCE"

sTitle      BYTE "NIGHT VAULT - Launcher",0
sBrand      BYTE " NIGHT VAULT ",0
sCrumb      BYTE 0AFh," ",0
sVersion    BYTE " v1.0 ",0
sCredit     BYTE " COAL LAB  ",0FAh,"  BAHRIA UNIVERSITY ISLAMABAD  ",0FAh,"  CEL324 ",0
sTag        BYTE "32-BIT x86 MASM",0
sSub        BYTE "a stealth heist written in 32-bit x86 assembly",0
sPgMenu     BYTE "LAUNCHER",0
sPgBoot     BYTE "BOOT",0
sPgHOF      BYTE "HALL OF FAME",0
sPgCtl      BYTE "CONTROLS",0
sPgInsp     BYTE "LEVEL INSPECTOR",0

; status bars: pairs of "key", "label", ended by an empty string
sbMenu      BYTE "UP/DOWN",0,"SELECT",0,"ENTER",0,"OPEN",0,"1-5",0,"QUICK",0,"ESC",0,"EXIT",0,0
sbBack      BYTE "ANY KEY",0,"BACK",0,0
sbPick      BYTE "1-4",0,"INSPECT",0,"ESC",0,"BACK TO MENU",0,0
sbBoot      BYTE "PLEASE WAIT",0,"STARTING UP",0,0

sLoading    BYTE "LOADING ENGINE",0
sOK         BYTE "[ OK ]",0
sPct        BYTE "%  ",0
sReady      BYTE "ALL SYSTEMS READY",0
sSystem     BYTE " SYSTEM ",0
sLevelsV    BYTE "4 + RANDOM",0
sOf4        BYTE " / 4",0
sNone       BYTE "---",0
sRenderV    BYTE "SDL2 640x360",0
sFpsV       BYTE "60 FPS",0
sSourceV    BYTE "19 ASM MODULES",0
sLaunch     BYTE "Opening the game window...",0

sHOF        BYTE "H A L L   O F   F A M E",0
sHofSub     BYTE "the ten best heists  ",0FAh,"  sorted with QuickSort  ",0FAh,"  ranked by binary search",0
sNoScores   BYTE "No heists recorded yet. Go steal something!",0
hRank       BYTE "RANK",0
hThief      BYTE "THIEF",0
hLevel      BYTE "LEVEL",0
hStars      BYTE "STARS",0
hScore      BYTE "SCORE",0
sRnd        BYTE "RANDOM",0
medalCol    BYTE yellow, white, brown       ; gold, silver, bronze

sKeyboard   BYTE "KEYBOARD",0
sHowWin     BYTE "HOW TO WIN",0
keyCaps     LABEL BYTE
    mRow KEY_W, "WASD / ARROW KEYS"
    mRow KEY_W, "SHIFT"
    mRow KEY_W, "E"
    mRow KEY_W, "Q"
    mRow KEY_W, "P / ESC"
    mRow KEY_W, "M"
    mRow KEY_W, "F3"
    mRow KEY_W, "F12"
keyDesc     LABEL BYTE
    mRow DESC_W, "move the thief"
    mRow DESC_W, "sneak - your footsteps make no noise"
    mRow DESC_W, "hide in a locker / hack a terminal"
    mRow DESC_W, "throw a can to distract a guard"
    mRow DESC_W, "pause the game"
    mRow DESC_W, "mute sound and music"
    mRow DESC_W, "debug overlay - guard BFS paths"
    mRow DESC_W, "save a screenshot"
flowSteps   LABEL BYTE
    mRow FLOW_W, "KEYCARDS"
    mRow FLOW_W, "HACK TERMINAL"
    mRow FLOW_W, "OPEN VAULT"
    mRow FLOW_W, "DIAMOND"
    mRow FLOW_W, "EXIT"
rLab0       BYTE "SCORE",0
rTxt0       BYTE "(loot + 5000 + time bonus) x stealth multiplier",0
rLab1       BYTE "STEALTH",0
rTxt1       BYTE "x1.5 never seen    x1.2 seen, no alarm    x1.0 alarm",0
rLab2       BYTE "STARS",0
rTxt2       BYTE "1 escape    2 no alarm    3 never seen and under par time",0

sChoose     BYTE "CHOOSE A LEVEL TO INSPECT",0
sMissing    BYTE "level file missing",0
sInfo1      BYTE "Every tile is placed with SetConsoleCursorPosition. Then a depth-first",0
sInfo2      BYTE "search with an explicit stack checks that the diamond and the exit can",0
sInfo3      BYTE "be reached from the start.",0
sValid      BYTE "DFS VALIDATION",0
sDiaOK      BYTE "diamond reachable",0
sDiaBad     BYTE "DIAMOND UNREACHABLE",0
sExitOK     BYTE "exit reachable",0
sExitBad    BYTE "EXIT UNREACHABLE",0
sGuardsN    BYTE "guards ",0
sCamsN      BYTE "   cameras ",0
sLootN      BYTE "   loot $",0
sParN       BYTE "   par ",0
timeStr     BYTE 16 DUP(0)

; level inspector: character and colour of every tile type
tileChars   BYTE '.', 0DBh, ',', 'D', 'p', 'S', 'R', 'B', 'Y', 'V', 'E', 'L', 'T', '-', '/', '_'
tileColors  BYTE gray, lightGray, magenta, brown, green, brown, lightRed, lightBlue
            BYTE yellow, white, lightGreen, cyan, lightCyan, lightRed, gray, blue
itemChars   BYTE ' ', 'r', 'b', 'y', '$', 'g', '*', 'c'
itemColors  BYTE 0, lightRed, lightBlue, yellow, yellow, yellow, white, lightGray
LEG_COUNT   EQU 8
legChars    BYTE '@', 'G', 'C', '$', '*', 'V', 'T', 'E'
legColors   BYTE lightCyan, white + (red * 16), lightMagenta, yellow, white, white, lightCyan, lightGreen
legNames    LABEL BYTE
    mRow LABEL_W, "thief"
    mRow LABEL_W, "guard"
    mRow LABEL_W, "camera"
    mRow LABEL_W, "loot"
    mRow LABEL_W, "diamond"
    mRow LABEL_W, "vault"
    mRow LABEL_W, "terminal"
    mRow LABEL_W, "exit"

; night skyline: character and colour of every cell (built once)
skyChr      BYTE SKY_W * SKY_H DUP(?)
skyClr      BYTE SKY_W * SKY_H DUP(?)

.code
;------------------------------------------------------------------------------
; ClearScreen : clear the console and centre the BOX_W x BOX_H frame in the
;   visible window.  originX/originY are added to every coordinate.
;------------------------------------------------------------------------------
ClearScreen PROC
    mov  eax, lightGray
    call SetTextColor
    call Clrscr
    INVOKE GetConsoleScreenBufferInfo, hCon, ADDR csbi
    ; x = left + (width - BOX_W) / 2, never negative
    movzx eax, csbi.srWindow.Right
    movzx ecx, csbi.srWindow.Left
    sub  eax, ecx
    inc  eax                                ; visible width
    sub  eax, BOX_W
    sar  eax, 1
    xor  edx, edx
    test eax, eax
    cmovs eax, edx                          ; window too small -> 0
    add  eax, ecx
    mov  originX, eax
    ; y = top + (height - BOX_H) / 2
    movzx eax, csbi.srWindow.Bottom
    movzx ecx, csbi.srWindow.Top
    sub  eax, ecx
    inc  eax
    sub  eax, BOX_H
    sar  eax, 1
    xor  edx, edx
    test eax, eax
    cmovs eax, edx
    add  eax, ecx
    mov  originY, eax
    ret
ClearScreen ENDP

;------------------------------------------------------------------------------
; GotoCR col,row : SetConsoleCursorPosition, relative to the frame
;------------------------------------------------------------------------------
GotoCR PROC col:DWORD, row:DWORD
    mov  eax, col
    add  eax, originX
    mov  cpos.X, ax
    mov  eax, row
    add  eax, originY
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

; RepCh col,row,chr,count,clr : the same character count times
RepCh PROC USES ebx col:DWORD, row:DWORD, chr:DWORD, count:DWORD, clr:DWORD
    INVOKE GotoCR, col, row
    mov  eax, clr
    call SetTextColor
    mov  ebx, count
    jmp  repCheck
repLoop:
    mov  eax, chr
    call WriteChar
    dec  ebx
repCheck:
    test ebx, ebx
    jnz  repLoop
    ret
RepCh ENDP

PutCh PROC col:DWORD, row:DWORD, chr:DWORD, clr:DWORD
    INVOKE RepCh, col, row, chr, 1, clr
    ret
PutCh ENDP

; PutCenter row,pText,clr : centred horizontally in the frame
PutCenter PROC row:DWORD, pText:PTR BYTE, clr:DWORD
    INVOKE Str_length, pText
    mov  ecx, BOX_W
    sub  ecx, eax
    shr  ecx, 1
    INVOKE PutStr, ecx, row, pText, clr
    ret
PutCenter ENDP

; DigitCount : EAX = value -> ECX = number of decimal digits
DigitCount PROC USES eax ebx edx
    mov  ebx, 10
    xor  ecx, ecx
digit:
    xor  edx, edx
    div  ebx
    inc  ecx
    test eax, eax
    jnz  digit
    ret
DigitCount ENDP

;------------------------------------------------------------------------------
; DrawFrame pTitle : clear, then draw the double-line frame with the page
;   title in the top border and the credits in the bottom border
;------------------------------------------------------------------------------
DrawFrame PROC USES ebx pTitle:PTR BYTE
    call ClearScreen
    ; top and bottom borders
    INVOKE PutCh, 0, 0, 0C9h, FRAME_CLR
    INVOKE RepCh, 1, 0, 0CDh, BOX_W - 2, FRAME_CLR
    INVOKE PutCh, BOX_W - 1, 0, 0BBh, FRAME_CLR
    INVOKE PutCh, 0, BOX_H - 1, 0C8h, FRAME_CLR
    INVOKE RepCh, 1, BOX_H - 1, 0CDh, BOX_W - 2, FRAME_CLR
    INVOKE PutCh, BOX_W - 1, BOX_H - 1, 0BCh, FRAME_CLR
    ; sides
    mov  ebx, 1
sides:
    INVOKE PutCh, 0, ebx, 0BAh, FRAME_CLR
    INVOKE PutCh, BOX_W - 1, ebx, 0BAh, FRAME_CLR
    inc  ebx
    cmp  ebx, BOX_H - 1
    jb   sides
    ; thin separator above the status bar
    INVOKE PutCh, 0, SEP_ROW, 0C7h, FRAME_CLR
    INVOKE RepCh, 1, SEP_ROW, 0C4h, BOX_W - 2, FRAME_CLR
    INVOKE PutCh, BOX_W - 1, SEP_ROW, 0B6h, FRAME_CLR

    ; "NIGHT VAULT >> PAGE" in the top border
    INVOKE PutCh, 3, 0, 0B5h, FRAME_CLR
    INVOKE PutStr, 4, 0, ADDR sBrand, white
    INVOKE PutStr, 17, 0, ADDR sCrumb, yellow
    INVOKE PutStr, 19, 0, pTitle, lightCyan
    INVOKE Str_length, pTitle
    lea  ebx, [eax + 19]
    INVOKE PutCh, ebx, 0, ' ', lightGray
    inc  ebx
    INVOKE PutCh, ebx, 0, 0C6h, FRAME_CLR
    INVOKE PutCh, BOX_W - 10, 0, 0B5h, FRAME_CLR
    INVOKE PutStr, BOX_W - 9, 0, ADDR sVersion, gray
    INVOKE PutCh, BOX_W - 3, 0, 0C6h, FRAME_CLR

    ; credits centred in the bottom border
    INVOKE Str_length, ADDR sCredit
    mov  ebx, BOX_W
    sub  ebx, eax
    shr  ebx, 1
    lea  eax, [ebx - 1]
    INVOKE PutCh, eax, BOX_H - 1, 0B5h, FRAME_CLR
    INVOKE PutStr, ebx, BOX_H - 1, ADDR sCredit, gray
    INVOKE Str_length, ADDR sCredit
    add  eax, ebx
    INVOKE PutCh, eax, BOX_H - 1, 0C6h, FRAME_CLR

    INVOKE PutStr, BOX_W - 17, BAR_ROW, ADDR sTag, FRAME_CLR
    ret
DrawFrame ENDP

;------------------------------------------------------------------------------
; StatusBar pList : key caps and labels, e.g.  [ENTER] OPEN  [ESC] EXIT
;------------------------------------------------------------------------------
StatusBar PROC USES ebx esi edi pList:PTR BYTE
    mov  esi, pList
    mov  edi, 2                             ; column
nextPair:
    cmp  BYTE PTR [esi], 0
    je   done
    ; the key, black on grey
    INVOKE PutCh, edi, BAR_ROW, ' ', CAP_CLR
    inc  edi
    INVOKE PutStr, edi, BAR_ROW, esi, CAP_CLR
    INVOKE Str_length, esi
    add  edi, eax
    lea  esi, [esi + eax + 1]               ; next string
    INVOKE PutCh, edi, BAR_ROW, ' ', CAP_CLR
    add  edi, 2
    ; its label
    INVOKE PutStr, edi, BAR_ROW, esi, gray
    INVOKE Str_length, esi
    lea  edi, [edi + eax + 3]
    lea  esi, [esi + eax + 1]
    jmp  nextPair
done:
    ret
StatusBar ENDP

;------------------------------------------------------------------------------
; PutBanner row : block-letter logo.  Pass 0 draws a shade shadow one cell
;   down and right of every 'X', pass 1 draws the solid blocks on top.
;------------------------------------------------------------------------------
PutBanner PROC USES ebx esi edi, row:DWORD
    LOCAL pass:DWORD
    mov  pass, 0
passLoop:
    xor  ebx, ebx                           ; logo line
lineLoop:
    mov  esi, bannerTab[ebx*4]
    xor  edi, edi                           ; column in the line
charLoop:
    mov  al, [esi + edi]
    test al, al
    jz   nextLine
    cmp  al, 'X'
    jne  nextChar
    mov  eax, row
    add  eax, ebx
    lea  ecx, [edi + LOGO_COL]
    cmp  pass, 0
    jne  solid
    inc  eax                                ; shadow: one down, one right
    inc  ecx
    INVOKE PutCh, ecx, eax, 0B0h, FRAME_CLR
    jmp  nextChar
solid:
    mov  edx, bannerCol[ebx*4]
    INVOKE PutCh, ecx, eax, 0DBh, edx
nextChar:
    inc  edi
    jmp  charLoop
nextLine:
    inc  ebx
    cmp  ebx, 5
    jb   lineLoop
    inc  pass
    cmp  pass, 2
    jb   passLoop
    ret
PutBanner ENDP

; DrawHeader : logo, subtitle and a small ornament line
DrawHeader PROC
    INVOKE PutBanner, 2
    INVOKE PutCenter, 8, ADDR sSub, gray
    INVOKE RepCh, 20, 9, 0C4h, 44, FRAME_CLR
    INVOKE PutCh, 41, 9, ' ', lightGray
    INVOKE PutCh, 42, 9, 0FEh, lightCyan
    INVOKE PutCh, 43, 9, ' ', lightGray
    ret
DrawHeader ENDP

;------------------------------------------------------------------------------
; MakeSkyline : random buildings with lit windows and a few stars
;   (Irvine RandomRange; the cells are a 2-D array of SKY_H rows x SKY_W)
;------------------------------------------------------------------------------
MakeSkyline PROC USES ebx esi edi
    LOCAL bldW:DWORD, bldH:DWORD
    ; empty night sky
    mov  edi, OFFSET skyChr
    mov  ecx, SKY_W * SKY_H
    mov  al, ' '
    rep  stosb
    mov  edi, OFFSET skyClr
    mov  ecx, SKY_W * SKY_H
    xor  al, al
    rep  stosb
    ; stars in the top two rows
    xor  ebx, ebx
starLoop:
    mov  eax, 100
    call RandomRange
    cmp  eax, 6
    jae  noStar
    mov  skyChr[ebx], 0FAh
    mov  skyClr[ebx], gray
    test eax, eax
    jnz  noStar
    mov  skyChr[ebx], '+'
    mov  skyClr[ebx], lightGray
noStar:
    inc  ebx
    cmp  ebx, SKY_W * 2
    jb   starLoop

    ; buildings: width 2..6, height 0..4 rows (0 = gap between blocks)
    xor  esi, esi                           ; x of the building
bldLoop:
    cmp  esi, SKY_W
    jae  done
    mov  eax, 5
    call RandomRange
    add  eax, 2
    mov  bldW, eax
    mov  eax, 5
    call RandomRange
    mov  bldH, eax
    xor  edi, edi                           ; column inside the building
colLoop:
    cmp  edi, bldW
    jae  nextBld
    lea  edx, [esi + edi]
    cmp  edx, SKY_W
    jae  nextBld
    mov  ebx, SKY_H
    sub  ebx, bldH                            ; top row of the building
rowLoop:
    cmp  ebx, SKY_H
    jae  nextCol
    push edx
    mov  eax, 100
    call RandomRange
    mov  ecx, eax                           ; ECX = chance of a lit window
    pop  edx
    imul eax, ebx, SKY_W                    ; index = row * SKY_W + col
    add  eax, edx
    mov  skyChr[eax], 0B1h                  ; wall
    mov  skyClr[eax], FRAME_CLR
    cmp  ecx, 20
    jae  nextRow
    mov  skyChr[eax], 0FEh                  ; window
    mov  skyClr[eax], yellow
    cmp  ecx, 8
    jb   nextRow
    mov  skyClr[eax], brown                 ; dimmer window
nextRow:
    inc  ebx
    jmp  rowLoop
nextCol:
    inc  edi
    jmp  colLoop
nextBld:
    add  esi, bldW
    jmp  bldLoop
done:
    ret
MakeSkyline ENDP

DrawSkyline PROC USES ebx esi edi
    xor  ebx, ebx
rowLoop:
    lea  eax, [ebx + SKY_ROW]
    INVOKE GotoCR, 1, eax
    imul esi, ebx, SKY_W
    lea  edi, [esi + SKY_W]
cellLoop:
    movzx eax, skyClr[esi]
    call SetTextColor
    movzx eax, skyChr[esi]
    call WriteChar
    inc  esi
    cmp  esi, edi
    jb   cellLoop
    inc  ebx
    cmp  ebx, SKY_H
    jb   rowLoop
    ret
DrawSkyline ENDP

;------------------------------------------------------------------------------
; AnyKey : polling loop with Irvine ReadKey + Delay
;------------------------------------------------------------------------------
AnyKey PROC
    INVOKE FlushConsoleInputBuffer, hIn
poll:
    mov  eax, 15
    call Delay
    call ReadKey                            ; ZF = 1 when no key is waiting
    jz   poll
    ret
AnyKey ENDP

;------------------------------------------------------------------------------
; WaitKey -> EAX = virtual key code of the next key press (ReadConsoleInput),
;   or 0 when the console window was resized (the page must be redrawn)
;------------------------------------------------------------------------------
WaitKey PROC
again:
    INVOKE ReadConsoleInput, hIn, ADDR inRec, 1, ADDR nRead
    cmp  nRead, 0
    je   again
    cmp  inRec.EventType, WINDOW_BUFFER_SIZE_EVENT
    je   resized
    cmp  inRec.EventType, KEY_EVENT
    jne  again
    cmp  inRec.Event.bKeyDown, 0
    je   again                              ; ignore key releases
    movzx eax, inRec.Event.wVirtualKeyCode
    ret
resized:
    xor  eax, eax
    ret
WaitKey ENDP

;------------------------------------------------------------------------------
; Boot screen (only the first time): progress bar and subsystem check list
;------------------------------------------------------------------------------
Boot PROC USES ebx esi
    INVOKE DrawFrame, ADDR sPgBoot
    call DrawHeader
    INVOKE StatusBar, ADDR sbBoot
    INVOKE PutStr, 22, 12, ADDR sLoading, lightGray
    INVOKE RepCh, 22, 13, 0B0h, 40, gray
    mov  ebx, 1                             ; step 1..40
    xor  esi, esi                           ; check-list lines shown
stepLoop:
    lea  eax, [ebx + 21]
    INVOKE PutCh, eax, 13, 0DBh, lightCyan
    ; percent = step * 100 / 40 = step * 5 / 2
    mov  eax, ebx
    mov  ecx, 5
    mul  ecx
    shr  eax, 1
    push eax
    INVOKE GotoCR, 63, 13
    mov  eax, white
    call SetTextColor
    pop  eax
    call WriteDec
    mov  edx, OFFSET sPct
    call WriteString
    ; every 6 steps one subsystem reports OK
    mov  eax, ebx
    xor  edx, edx
    mov  ecx, 6
    div  ecx
    test edx, edx
    jnz  noItem
    cmp  esi, 6
    jae  noItem
    lea  eax, [esi + 15]
    push eax
    INVOKE PutStr, 22, eax, ADDR sOK, lightGreen
    pop  eax
    imul edx, esi, BOOT_W
    add  edx, OFFSET bootNames
    INVOKE PutStr, 29, eax, edx, lightGray
    inc  esi
noItem:
    mov  eax, 22
    call Delay
    inc  ebx
    cmp  ebx, 40
    jbe  stepLoop
    INVOKE PutStr, 22, 22, ADDR sReady, lightGreen
    mov  eax, 450
    call Delay
    ret
Boot ENDP

;------------------------------------------------------------------------------
; DrawOptions : the five menu rows and the description of the selected one.
;   Called on every arrow key, so only these rows are redrawn.
;------------------------------------------------------------------------------
DrawOptions PROC USES ebx esi edi
    xor  ebx, ebx
optLoop:
    lea  edi, [ebx*2 + MENU_ROW]            ; screen row
    mov  esi, ebx
    shl  esi, 5                             ; row * OPT_W (32)
    add  esi, OFFSET options
    mov  al, bl
    add  al, '1'
    mov  numBuf[1], al                      ; "01".."05"
    INVOKE RepCh, 3, edi, ' ', 44, lightGray
    cmp  ebx, sel
    jne  normal
    INVOKE PutCh, 4, edi, 0AFh, yellow
    INVOKE RepCh, 6, edi, ' ', 40, SEL_CLR
    INVOKE PutStr, 8, edi, ADDR numBuf, SEL_CLR
    INVOKE PutStr, 13, edi, esi, SEL_CLR
    jmp  nextOpt
normal:
    INVOKE PutStr, 8, edi, ADDR numBuf, FRAME_CLR
    INVOKE PutStr, 13, edi, esi, lightGray
nextOpt:
    inc  ebx
    cmp  ebx, OPT_COUNT
    jb   optLoop

    INVOKE RepCh, 2, DESC_ROW, ' ', BOX_W - 4, lightGray
    mov  esi, sel
    shl  esi, 6                             ; sel * DESC_W (64)
    add  esi, OFFSET optDesc
    INVOKE PutCh, 6, DESC_ROW, 0AFh, lightCyan
    INVOKE PutStr, 8, DESC_ROW, esi, lightGray
    ret
DrawOptions ENDP

;------------------------------------------------------------------------------
; DrawPanel : the SYSTEM box on the right of the menu
;------------------------------------------------------------------------------
PANEL_L     EQU 50
PANEL_R     EQU 80
PANEL_T     EQU MENU_ROW
PANEL_B     EQU MENU_ROW + 8
VAL_COL     EQU 66

DrawPanel PROC USES ebx esi
    INVOKE PutCh, PANEL_L, PANEL_T, 0DAh, FRAME_CLR
    INVOKE RepCh, PANEL_L + 1, PANEL_T, 0C4h, PANEL_R - PANEL_L - 1, FRAME_CLR
    INVOKE PutCh, PANEL_R, PANEL_T, 0BFh, FRAME_CLR
    INVOKE PutCh, PANEL_L, PANEL_B, 0C0h, FRAME_CLR
    INVOKE RepCh, PANEL_L + 1, PANEL_B, 0C4h, PANEL_R - PANEL_L - 1, FRAME_CLR
    INVOKE PutCh, PANEL_R, PANEL_B, 0D9h, FRAME_CLR
    INVOKE PutStr, PANEL_L + 2, PANEL_T, ADDR sSystem, lightCyan
    ; sides and labels
    xor  ebx, ebx
lblLoop:
    lea  esi, [ebx + PANEL_T + 1]
    INVOKE PutCh, PANEL_L, esi, 0B3h, FRAME_CLR
    INVOKE PutCh, PANEL_R, esi, 0B3h, FRAME_CLR
    imul eax, ebx, LABEL_W
    add  eax, OFFSET panelLabels
    INVOKE PutStr, PANEL_L + 3, esi, eax, gray
    inc  ebx
    cmp  ebx, 7
    jb   lblLoop

    ; values
    INVOKE PutStr, VAL_COL, PANEL_T + 1, ADDR sLevelsV, white
    INVOKE GotoCR, VAL_COL, PANEL_T + 2
    mov  eax, lightGreen
    call SetTextColor
    mov  eax, unlockedLevels
    call WriteDec
    mov  eax, white
    call SetTextColor
    mov  edx, OFFSET sOf4
    call WriteString
    cmp  hiCount, 0
    jne  haveScores
    INVOKE PutStr, VAL_COL, PANEL_T + 3, ADDR sNone, gray
    INVOKE PutStr, VAL_COL, PANEL_T + 4, ADDR sNone, gray
    jmp  fixed
haveScores:
    INVOKE GotoCR, VAL_COL, PANEL_T + 3
    mov  eax, yellow
    call SetTextColor
    mov  eax, hiScores.score                ; entry 0 = best (list is sorted)
    call WriteDec
    INVOKE PutStr, VAL_COL, PANEL_T + 4, ADDR hiScores.pname, lightCyan
fixed:
    INVOKE PutStr, VAL_COL, PANEL_T + 5, ADDR sRenderV, white
    INVOKE PutStr, VAL_COL, PANEL_T + 6, ADDR sFpsV, white
    INVOKE PutStr, VAL_COL, PANEL_T + 7, ADDR sSourceV, white
    ret
DrawPanel ENDP

; DrawMenu : the whole main page
DrawMenu PROC
    INVOKE Scores_Load
    INVOKE Progress_Load
    INVOKE DrawFrame, ADDR sPgMenu
    call DrawHeader
    call DrawPanel
    call DrawSkyline
    call DrawOptions
    INVOKE StatusBar, ADDR sbMenu
    ret
DrawMenu ENDP

;------------------------------------------------------------------------------
; Hall of fame table
;------------------------------------------------------------------------------
ShowScores PROC USES ebx esi edi
    INVOKE DrawFrame, ADDR sPgHOF
    INVOKE Scores_Load
    INVOKE PutCenter, 2, ADDR sHOF, yellow
    INVOKE PutCenter, 3, ADDR sHofSub, gray
    INVOKE RepCh, 12, 5, ' ', 60, HEAD_CLR
    INVOKE PutStr, 14, 5, ADDR hRank, HEAD_CLR
    INVOKE PutStr, 22, 5, ADDR hThief, HEAD_CLR
    INVOKE PutStr, 40, 5, ADDR hLevel, HEAD_CLR
    INVOKE PutStr, 50, 5, ADDR hStars, HEAD_CLR
    INVOKE PutStr, 65, 5, ADDR hScore, HEAD_CLR
    cmp  hiCount, 0
    jne  list
    INVOKE PutCenter, 10, ADDR sNoScores, lightGray
    jmp  finish
list:
    xor  ebx, ebx
    mov  esi, OFFSET hiScores
rowLoop:
    cmp  ebx, hiCount
    jae  finish
    lea  edi, [ebx + 7]
    ; rank colour: gold, silver, bronze, then grey
    mov  eax, gray
    cmp  ebx, 3
    jae  @F
    movzx eax, medalCol[ebx]
@@: push eax
    INVOKE GotoCR, 14, edi
    pop  eax
    call SetTextColor
    mov  al, '#'
    call WriteChar
    lea  eax, [ebx + 1]
    call WriteDec
    ASSUME esi:PTR HISCORE
    lea  edx, [esi].pname
    INVOKE PutStr, 22, edi, edx, white
    INVOKE GotoCR, 40, edi
    mov  eax, lightGray
    call SetTextColor
    mov  eax, [esi].level
    cmp  eax, LEVEL_RANDOM
    jne  lvlNum
    mov  edx, OFFSET sRnd
    call WriteString
    jmp  starCol
lvlNum:
    call WriteDec
starCol:
    INVOKE GotoCR, 50, edi
    xor  ecx, ecx
starLoop:
    mov  eax, gray
    mov  edx, 0FAh
    cmp  ecx, [esi].stars
    jae  @F
    mov  eax, yellow
    mov  edx, '*'
@@: call SetTextColor
    mov  eax, edx
    call WriteChar
    mov  al, ' '
    call WriteChar
    inc  ecx
    cmp  ecx, 3
    jb   starLoop
    ; score, right-aligned so the digits line up under SCORE
    mov  eax, [esi].score
    call DigitCount
    mov  eax, 70
    sub  eax, ecx
    INVOKE GotoCR, eax, edi
    mov  eax, lightCyan
    call SetTextColor
    mov  eax, [esi].score
    call WriteDec
    ASSUME esi:NOTHING
    add  esi, SIZEOF HISCORE
    inc  ebx
    jmp  rowLoop
finish:
    INVOKE StatusBar, ADDR sbBack
    call AnyKey
    ret
ShowScores ENDP

;------------------------------------------------------------------------------
; Level inspector : level list, then colour map + DFS reachability check
;------------------------------------------------------------------------------
; LevelStats : "guards n   cameras n   loot $n   par m:ss" at the cursor
LevelStats PROC
    mov  eax, gray
    call SetTextColor
    mov  edx, OFFSET sGuardsN
    call WriteString
    mov  eax, white
    call SetTextColor
    mov  eax, guardCount
    call WriteDec
    mov  eax, gray
    call SetTextColor
    mov  edx, OFFSET sCamsN
    call WriteString
    mov  eax, white
    call SetTextColor
    mov  eax, cameraCount
    call WriteDec
    mov  eax, gray
    call SetTextColor
    mov  edx, OFFSET sLootN
    call WriteString
    mov  eax, yellow
    call SetTextColor
    mov  eax, lootInLevel
    call WriteDec
    mov  eax, gray
    call SetTextColor
    mov  edx, OFFSET sParN
    call WriteString
    mov  eax, parSeconds
    imul eax, FPS
    INVOKE TimeToStr, eax, ADDR timeStr
    mov  eax, white
    call SetTextColor
    mov  edx, OFFSET timeStr
    call WriteString
    ret
LevelStats ENDP

Inspect PROC USES ebx esi edi
    LOCAL tx:DWORD, ty:DWORD, n:DWORD, result:DWORD
picker:
    INVOKE DrawFrame, ADDR sPgInsp
    INVOKE PutStr, 6, 2, ADDR sChoose, lightCyan
    INVOKE RepCh, 6, 3, 0C4h, 72, FRAME_CLR
    mov  ebx, 1
pickLoop:
    lea  edi, [ebx*2 + 3]                   ; rows 5, 7, 9, 11
    mov  al, bl
    add  al, '0'
    mov  capBuf[1], al
    INVOKE PutStr, 8, edi, ADDR capBuf, CAP_CLR
    INVOKE Level_Load, ebx
    test eax, eax
    jz   missing
    INVOKE PutStr, 13, edi, ADDR levelName, white
    INVOKE GotoCR, 32, edi
    call LevelStats
    jmp  nextPick
missing:
    INVOKE PutStr, 13, edi, ADDR sMissing, lightRed
nextPick:
    inc  ebx
    cmp  ebx, NUM_LEVELS
    jbe  pickLoop
    INVOKE PutStr, 6, 15, ADDR sInfo1, gray
    INVOKE PutStr, 6, 16, ADDR sInfo2, gray
    INVOKE PutStr, 6, 17, ADDR sInfo3, gray
    INVOKE StatusBar, ADDR sbPick
    INVOKE FlushConsoleInputBuffer, hIn
ask:
    call WaitKey
    test eax, eax
    jz   picker                             ; window resized
    cmp  eax, VK_ESCAPE_K
    je   quit
    sub  eax, '1'
    cmp  eax, NUM_LEVELS - 1
    ja   ask                                ; unsigned compare = range check
    inc  eax
    mov  n, eax
    INVOKE Level_Load, n
    test eax, eax
    jz   ask

    INVOKE DrawFrame, ADDR levelName
    ; ---- map, two console columns per tile ----
    xor  esi, esi
    mov  ty, 0
rowLoop:
    mov  eax, ty
    inc  eax                                ; map rows 1..20
    INVOKE GotoCR, 2, eax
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
    lea  eax, [eax*2 + 2]
    mov  ecx, startTY
    inc  ecx
    INVOKE PutCh, eax, ecx, '@', lightCyan
    xor  ebx, ebx
    mov  esi, OFFSET guards
gLoop:
    cmp  ebx, guardCount
    jae  cams
    ASSUME esi:PTR GUARD
    mov  eax, [esi].px
    sar  eax, TILE_SHIFT - 1                ; tile * 2 columns
    add  eax, 2
    mov  ecx, [esi].py
    sar  ecx, TILE_SHIFT
    inc  ecx
    ASSUME esi:NOTHING
    INVOKE PutCh, eax, ecx, 'G', white + (red * 16)
    add  esi, SIZEOF GUARD
    inc  ebx
    jmp  gLoop
cams:
    xor  ebx, ebx
    mov  esi, OFFSET cameras
cLoop:
    cmp  ebx, cameraCount
    jae  legend
    ASSUME esi:PTR CAMERA
    mov  eax, [esi].tx
    lea  eax, [eax*2 + 2]
    mov  ecx, [esi].ty
    inc  ecx
    ASSUME esi:NOTHING
    INVOKE PutCh, eax, ecx, 'C', lightMagenta
    add  esi, SIZEOF CAMERA
    inc  ebx
    jmp  cLoop

legend:
    ; ---- legend: symbol + name, packed from the left ----
    mov  edi, 2                             ; column
    xor  ebx, ebx
legLoop:
    movzx eax, legChars[ebx]
    movzx ecx, legColors[ebx]
    INVOKE PutCh, edi, 22, eax, ecx
    add  edi, 2
    imul esi, ebx, LABEL_W
    add  esi, OFFSET legNames
    INVOKE PutStr, edi, 22, esi, gray
    INVOKE Str_length, esi
    lea  edi, [edi + eax + 3]
    inc  ebx
    cmp  ebx, LEG_COUNT
    jb   legLoop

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
@@: INVOKE PutStr, 19, 23, edx, eax
    mov  edx, OFFSET sExitOK
    mov  eax, lightGreen
    bt   result, 1
    jc   @F
    mov  edx, OFFSET sExitBad
    mov  eax, lightRed
@@: INVOKE PutStr, 41, 23, edx, eax
    INVOKE GotoCR, 2, 24
    call LevelStats
    INVOKE StatusBar, ADDR sbBack
    call AnyKey
    jmp  picker
quit:
    ret
Inspect ENDP

;------------------------------------------------------------------------------
; Controls page
;------------------------------------------------------------------------------
ShowControls PROC USES ebx esi edi
    INVOKE DrawFrame, ADDR sPgCtl
    INVOKE PutStr, 6, 2, ADDR sKeyboard, lightCyan
    INVOKE RepCh, 6, 3, 0C4h, 72, FRAME_CLR
    xor  ebx, ebx
keyLoop:
    lea  esi, [ebx + 4]                     ; rows 4..11
    imul edi, ebx, KEY_W
    add  edi, OFFSET keyCaps
    INVOKE Str_length, edi                  ; a key cap as wide as its text
    add  eax, 2
    INVOKE RepCh, 8, esi, ' ', eax, CAP_CLR
    INVOKE PutStr, 9, esi, edi, CAP_CLR
    mov  eax, ebx
    shl  eax, 6                             ; * DESC_W (64)
    add  eax, OFFSET keyDesc
    INVOKE PutStr, 31, esi, eax, lightGray
    inc  ebx
    cmp  ebx, 8
    jb   keyLoop

    INVOKE PutStr, 6, 13, ADDR sHowWin, yellow
    INVOKE RepCh, 6, 14, 0C4h, 72, FRAME_CLR
    ; goal as a chain of tags:  KEYCARDS >> HACK TERMINAL >> ... >> EXIT
    mov  esi, 8                             ; column
    xor  ebx, ebx
flowLoop:
    mov  edi, ebx
    shl  edi, 4                             ; * FLOW_W (16)
    add  edi, OFFSET flowSteps
    INVOKE Str_length, edi
    push eax
    add  eax, 2
    INVOKE RepCh, esi, 16, ' ', eax, SEL_CLR
    lea  eax, [esi + 1]
    INVOKE PutStr, eax, 16, edi, SEL_CLR
    pop  eax
    lea  esi, [esi + eax + 2]
    cmp  ebx, 4
    je   rules
    inc  esi
    INVOKE PutCh, esi, 16, 0AFh, yellow
    add  esi, 2
    inc  ebx
    jmp  flowLoop
rules:
    INVOKE PutStr, 8, 18, ADDR rLab0, white
    INVOKE PutStr, 18, 18, ADDR rTxt0, lightGray
    INVOKE PutStr, 8, 19, ADDR rLab1, white
    INVOKE PutStr, 18, 19, ADDR rTxt1, lightGray
    INVOKE PutStr, 8, 20, ADDR rLab2, white
    INVOKE PutStr, 18, 20, ADDR rTxt2, lightGray
    INVOKE StatusBar, ADDR sbBack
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
    INVOKE SetConsoleOutputCP, 437          ; block and box characters
    INVOKE SetConsoleTitle, ADDR sTitle
    INVOKE SetConsoleCursorInfo, hCon, ADDR cursorInfo
    ; also report window resizes, so the frame can be centred again
    INVOKE GetConsoleMode, hIn, ADDR conMode
    or   conMode, ENABLE_WINDOW_INPUT
    INVOKE SetConsoleMode, hIn, conMode
    cmp  booted, 0
    jne  menu
    mov  booted, 1
    call MakeSkyline
    call Boot
menu:
    call DrawMenu
    INVOKE FlushConsoleInputBuffer, hIn
keyLoop:
    call WaitKey
    test eax, eax
    jz   menu                               ; resized: redraw everything
    cmp  eax, VK_UP_K
    jne  @F
    dec  sel
    jns  moved
    mov  sel, OPT_COUNT - 1
    jmp  moved
@@: cmp  eax, VK_DOWN_K
    jne  @F
    inc  sel
    cmp  sel, OPT_COUNT
    jb   moved
    mov  sel, 0
moved:
    call DrawOptions
    jmp  keyLoop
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
    call DrawOptions
    mov  eax, sel
    cmp  eax, 0
    jne  @F
    INVOKE RepCh, 2, DESC_ROW, ' ', BOX_W - 4, lightGray
    INVOKE PutCh, 6, DESC_ROW, 0AFh, lightGreen
    INVOKE PutStr, 8, DESC_ROW, ADDR sLaunch, lightGreen
    mov  eax, 300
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
