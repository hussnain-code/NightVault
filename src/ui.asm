;==============================================================================
; ui.asm  -  every screen of the game that is not the level itself
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
;   title screen (procedural night skyline), main menu, level select,
;   mission briefing (typewriter text + blueprint mini-map), pause,
;   busted, mission complete (stars + score), name entry, hall of fame,
;   how-to-play and the in-game HUD.
;
; Concepts shown here: 2-D string arrays (menu items, level names),
; scaled-index addressing, an own LCG (Microsoft constants) for the
; skyline, FPU square root for the moon disc, SHL/SHR/AND bit tricks
; for colours, Irvine32 Str_length.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC UI_Title, UI_Menu, UI_LevelSelect, UI_Brief, UI_Pause, UI_Busted
PUBLIC UI_Complete, UI_NameEntry, UI_Scores, UI_Help, UI_DrawHUD, UI_DrawPanel

EXTERN timeBonus:DWORD, stealthPct:DWORD     ; defined PUBLIC in game.asm

MENU_W      EQU 16                      ; bytes per row of the menu string table
MENU_COUNT  EQU 7
NAME_ROW    EQU 16                      ; bytes per row of the level name table
MAX_BLD     EQU 40                      ; skyline buildings
NUM_STARS   EQU 60

; one fixed-width row of a 2-D string array
mRow MACRO rowW, text
    LOCAL s
s   BYTE text
    BYTE rowW - ($ - s) DUP(0)
ENDM

.data
; ---------------- 2-D string arrays ----------------
menuItems   LABEL BYTE
    mRow MENU_W, "NEW GAME"
    mRow MENU_W, "CONTINUE"
    mRow MENU_W, "LEVEL SELECT"
    mRow MENU_W, "RANDOM HEIST"
    mRow MENU_W, "HALL OF FAME"
    mRow MENU_W, "HOW TO PLAY"
    mRow MENU_W, "QUIT"

lvlNames    LABEL BYTE
    mRow NAME_ROW, "PAWN SHOP"
    mRow NAME_ROW, "CITY BANK"
    mRow NAME_ROW, "THE MUSEUM"
    mRow NAME_ROW, "NIGHT VAULT HQ"
lvlIcons    DWORD SPR_CASH, SPR_GOLD, SPR_DIAMOND, SPR_VAULTDOOR

pauseItems  LABEL BYTE
    mRow MENU_W, "RESUME"
    mRow MENU_W, "RESTART"
    mRow MENU_W, "QUIT TO MENU"

; mini-map colour of every tile type (blueprint on the briefing screen)
mapColors   DWORD 0FF1A2140h, 0FF6A7AAAh, 0FF3A2448h, 0FF4A3A2Ah
            DWORD 0FF1F5A33h, 0FF4A3A2Ah, COL_RED,    COL_BLUE
            DWORD COL_GOLD,   0FFB0B8D0h, COL_GREEN,  0FF3A4A6Ah
            DWORD COL_CYAN,   0FFFF2040h, 0FF2A3150h, 0FF2A3A5Ah
keyTints    DWORD COL_RED, COL_BLUE, COL_GOLD

; ---------------- skyline (generated once) ----------------
uiSeed      DWORD 20261216
skyReady    DWORD 0
bldCount    DWORD 0
bldX        SDWORD MAX_BLD DUP(0)
bldW        DWORD MAX_BLD DUP(0)
bldH        DWORD MAX_BLD DUP(0)
bldSeed     DWORD MAX_BLD DUP(0)
starX       WORD NUM_STARS DUP(0)
starY       WORD NUM_STARS DUP(0)

; ---------------- misc ----------------
numBuf      BYTE 16 DUP(0)
timeBuf     BYTE 16 DUP(0)
lineBuf     BYTE 64 DUP(0)
lastRank    DWORD MAX_SCORES
defName     BYTE "THIEF",0
strLogo     BYTE "NIGHT VAULT",0
strLevel    BYTE "LEVEL ",0
strRandom   BYTE "RND",0
strX        BYTE "X",0
strDollar   BYTE "$",0
strCursor   BYTE "_",0
szBusted    BYTE "BUSTED!",0

.code
;==============================================================================
; small helpers
;==============================================================================

; UiRand n -> EAX = 0..n-1   (own LCG: seed = seed*214013 + 2531011)
UiRand PROC n:DWORD
    mov  eax, uiSeed
    imul eax, 214013
    add  eax, 2531011
    mov  uiSeed, eax
    shr  eax, 16
    and  eax, 7FFFh
    xor  edx, edx
    div  n
    mov  eax, edx
    ret
UiRand ENDP

; DrawNum value, x, y, scale, color
DrawNum PROC v:SDWORD, x:SDWORD, y:SDWORD, sc:DWORD, col:DWORD
    INVOKE IntToStr, v, ADDR numBuf
    INVOKE DrawText, ADDR numBuf, x, y, sc, col
    ret
DrawNum ENDP

; DrawNumR value, rightX, y, scale, color  (right aligned)
DrawNumR PROC v:SDWORD, rx:SDWORD, y:SDWORD, sc:DWORD, col:DWORD
    INVOKE IntToStr, v, ADDR numBuf
    INVOKE TextWidth, ADDR numBuf, sc
    mov  ecx, rx
    sub  ecx, eax
    INVOKE DrawText, ADDR numBuf, ecx, y, sc, col
    ret
DrawNumR ENDP

; Blink -> EAX = 1 for half a second, 0 for the next half
Blink PROC
    mov  eax, frameCount
    shr  eax, 5
    and  eax, 1
    ret
Blink ENDP

; ConfirmHit -> EAX non-zero if ENTER / keypad ENTER / SPACE was pressed
ConfirmHit PROC USES ebx
    INVOKE KeyHit, SC_RETURN
    mov  ebx, eax
    INVOKE KeyHit, SC_KP_ENTER
    or   ebx, eax
    INVOKE KeyHit, SC_SPACE
    or   eax, ebx
    ret
ConfirmHit ENDP

; NavMenu count : UP/DOWN (or W/S) move menuIndex with wrap-around
NavMenu PROC USES ebx cnt:DWORD
    INVOKE KeyHit, SC_UP
    mov  ebx, eax
    INVOKE KeyHit, SC_W
    or   eax, ebx
    jz   notUp
    mPlay SFX_MENU
    dec  menuIndex
    jns  notUp
    mov  eax, cnt
    dec  eax
    mov  menuIndex, eax
notUp:
    INVOKE KeyHit, SC_DOWN
    mov  ebx, eax
    INVOKE KeyHit, SC_S
    or   eax, ebx
    jz   done
    mPlay SFX_MENU
    inc  menuIndex
    mov  eax, menuIndex
    cmp  eax, cnt
    jb   done
    mov  menuIndex, 0
done:
    ret
NavMenu ENDP

; FadeIn : black overlay that disappears during the first half second
FadeIn PROC
    mov  eax, 32
    sub  eax, stateTimer
    jle  done
    shl  eax, 27                            ; alpha = (32 - t) * 8, in bits 24..31
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, eax
done:
    ret
FadeIn ENDP

; Dim alpha : darken the whole screen (alpha 0..255)
Dim PROC alpha:DWORD
    mov  eax, alpha
    shl  eax, 24
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, eax
    ret
Dim ENDP

;------------------------------------------------------------------------------
; UI_DrawPanel x, y, w, h : translucent panel with border and cyan accent
;------------------------------------------------------------------------------
UI_DrawPanel PROC x:SDWORD, y:SDWORD, w:SDWORD, h:SDWORD
    INVOKE FillRect, x, y, w, h, 0F00D1430h
    INVOKE DrawRect, x, y, w, h, COL_LINE
    INVOKE FillRect, x, y, w, 2, COL_CYAN
    ret
UI_DrawPanel ENDP

;------------------------------------------------------------------------------
; DrawDisc cx, cy, r, color : filled circle, one row at a time (FPU sqrt)
;------------------------------------------------------------------------------
DrawDisc PROC USES ebx ctrX:SDWORD, ctrY:SDWORD, rad:SDWORD, col:DWORD
    LOCAL dy:SDWORD, tmp:SDWORD, half:SDWORD
    mov  eax, rad
    neg  eax
    mov  dy, eax
rowLoop:
    mov  eax, dy
    cmp  eax, rad
    jg   done
    mov  eax, rad
    imul eax, eax
    mov  ecx, dy
    imul ecx, ecx
    sub  eax, ecx                           ; r^2 - dy^2
    mov  tmp, eax
    fild tmp
    fsqrt
    fistp half
    mov  eax, ctrX
    sub  eax, half
    mov  ecx, ctrY
    add  ecx, dy
    mov  ebx, half
    lea  ebx, [ebx*2 + 1]
    INVOKE FillRect, eax, ecx, ebx, 1, col
    inc  dy
    jmp  rowLoop
done:
    ret
DrawDisc ENDP

;==============================================================================
; Backdrop : night sky gradient, stars, moon and a procedural city skyline
;==============================================================================
BuildSkyline PROC USES ebx esi edi
    mov  skyReady, 1
    xor  ebx, ebx                           ; building index
    mov  esi, -8                            ; x cursor
bldLoop:
    cmp  ebx, MAX_BLD
    jae  stars
    cmp  esi, SCREEN_W
    jge  stars
    mov  bldX[ebx*4], esi
    INVOKE UiRand, 32
    add  eax, 20
    mov  bldW[ebx*4], eax
    add  esi, eax
    INVOKE UiRand, 4
    add  esi, eax                           ; small gap
    INVOKE UiRand, 120
    add  eax, 40
    mov  bldH[ebx*4], eax
    INVOKE UiRand, 7FFFh
    shl  eax, 8
    or   eax, ebx
    mov  bldSeed[ebx*4], eax
    inc  ebx
    jmp  bldLoop
stars:
    mov  bldCount, ebx
    xor  ebx, ebx
starLoop:
    INVOKE UiRand, SCREEN_W
    mov  starX[ebx*2], ax
    INVOKE UiRand, 190
    mov  starY[ebx*2], ax
    inc  ebx
    cmp  ebx, NUM_STARS
    jb   starLoop
    ret
BuildSkyline ENDP

; DrawWindows i : lit / dark windows of building i (deterministic LCG per building)
DrawWindows PROC USES ebx esi edi i:DWORD
    LOCAL seed:DWORD, top:SDWORD, wx:SDWORD, wy:SDWORD, bw:DWORD
    mov  ebx, i
    mov  eax, bldSeed[ebx*4]
    mov  seed, eax
    mov  eax, bldW[ebx*4]
    mov  bw, eax
    mov  eax, SCREEN_H
    sub  eax, bldH[ebx*4]
    mov  top, eax
    mov  esi, 8                             ; row offset inside the building
rowL:
    mov  eax, bldH[ebx*4]
    sub  eax, 8
    cmp  esi, eax
    jge  done
    mov  edi, 4                             ; column offset
colL:
    mov  eax, bw
    sub  eax, 6
    cmp  edi, eax
    jge  nextRow
    mov  eax, seed
    imul eax, 1103515245
    add  eax, 12345
    mov  seed, eax
    shr  eax, 16
    mov  ecx, eax
    and  ecx, 7
    ; a few windows switch on/off slowly so the city looks alive
    mov  edx, eax
    shr  edx, 4
    and  edx, 127
    push eax
    mov  eax, frameCount
    shr  eax, 6
    and  eax, 127
    cmp  eax, edx
    pop  eax
    jne  @F
    xor  ecx, 1
@@: mov  edx, 0FF121833h                    ; dark window
    cmp  ecx, 1
    ja   pick
    mov  edx, 0FFFFC864h                    ; warm light
    test ecx, ecx
    jz   pick
    mov  edx, 0FF7FD8F0h                    ; cool TV light
pick:
    mov  eax, bldX[ebx*4]
    add  eax, edi
    mov  wx, eax
    mov  eax, top
    add  eax, esi
    mov  wy, eax
    INVOKE FillRect, wx, wy, 3, 4, edx
    add  edi, 7
    jmp  colL
nextRow:
    add  esi, 9
    jmp  rowL
done:
    ret
DrawWindows ENDP

DrawBackdrop PROC USES ebx esi edi
    cmp  skyReady, 0
    jne  @F
    call BuildSkyline
@@:
    ; ---- sky gradient: 18 bands, colour channels built with SHL / OR ----
    xor  ebx, ebx
band:
    mov  eax, ebx                           ; red   = 5 + i
    add  eax, 5
    shl  eax, 16
    mov  ecx, ebx                           ; green = 7 + i/2
    shr  ecx, 1
    add  ecx, 7
    shl  ecx, 8
    or   eax, ecx
    lea  ecx, [ebx + ebx*2 + 15]            ; blue  = 15 + 3i
    or   eax, ecx
    or   eax, 0FF000000h
    mov  ecx, ebx
    imul ecx, 20
    INVOKE FillRect, 0, ecx, SCREEN_W, 20, eax
    inc  ebx
    cmp  ebx, 18
    jb   band

    ; ---- twinkling stars ----
    xor  ebx, ebx
starL:
    movzx esi, starX[ebx*2]
    movzx edi, starY[ebx*2]
    mov  eax, frameCount
    lea  ecx, [ebx + ebx*8]
    add  eax, ecx
    and  eax, 127
    mov  edx, 0FF5A6490h
    cmp  eax, 10
    ja   @F
    mov  edx, 0FFFFFFFFh
@@: INVOKE FillRect, esi, edi, 1, 1, edx
    inc  ebx
    cmp  ebx, NUM_STARS
    jb   starL

    ; ---- moon with a soft glow ----
    INVOKE DrawDisc, 540, 62, 30, 10A0C0FFh
    INVOKE DrawDisc, 540, 62, 23, 18A0C0FFh
    INVOKE DrawDisc, 540, 62, 17, 0FFE8EEFFh
    INVOKE DrawDisc, 546, 57, 4, 0FFC9D2EEh
    INVOKE DrawDisc, 534, 68, 3, 0FFC9D2EEh

    ; ---- far skyline (silhouettes) ----
    xor  ebx, ebx
farL:
    cmp  ebx, bldCount
    jae  nearSky
    mov  eax, bldX[ebx*4]
    add  eax, 13
    mov  ecx, bldH[ebx*4]
    add  ecx, 34
    mov  edx, SCREEN_H
    sub  edx, ecx
    INVOKE FillRect, eax, edx, bldW[ebx*4], ecx, 0FF0C1228h
    inc  ebx
    jmp  farL

    ; ---- near skyline with windows ----
nearSky:
    xor  ebx, ebx
nearL:
    cmp  ebx, bldCount
    jae  ground
    mov  ecx, bldH[ebx*4]
    mov  edx, SCREEN_H
    sub  edx, ecx
    mov  esi, edx
    INVOKE FillRect, bldX[ebx*4], esi, bldW[ebx*4], ecx, 0FF070A18h
    INVOKE FillRect, bldX[ebx*4], esi, bldW[ebx*4], 1, 0FF1D2647h
    ; antenna on every 5th building
    mov  eax, bldSeed[ebx*4]
    and  eax, 7
    cmp  eax, 3
    jne  noAntenna
    mov  eax, bldX[ebx*4]
    add  eax, 6
    sub  esi, 10
    INVOKE FillRect, eax, esi, 1, 10, 0FF1D2647h
    call Blink
    test eax, eax
    jz   noAntenna
    mov  eax, bldX[ebx*4]
    add  eax, 5
    dec  esi
    INVOKE FillRect, eax, esi, 3, 2, COL_RED
noAntenna:
    INVOKE DrawWindows, ebx
    inc  ebx
    jmp  nearL
ground:
    INVOKE FillRect, 0, SCREEN_H - 4, SCREEN_W, 4, 0FF05070Fh
    ret
DrawBackdrop ENDP

; DrawLogo y, scale : glowing NIGHT VAULT logo
DrawLogo PROC y:SDWORD, sc:DWORD
    mov  eax, y
    add  eax, 3
    INVOKE DrawTextC, ADDR strLogo, eax, sc, 0FF0B3A4Ah
    mov  eax, y
    add  eax, 1
    INVOKE DrawTextC, ADDR strLogo, eax, sc, 0FF1A8C99h
    INVOKE DrawTextC, ADDR strLogo, y, sc, COL_CYAN
    ret
DrawLogo ENDP

;==============================================================================
; TITLE SCREEN
;==============================================================================
UI_Title PROC
    INVOKE DrawBackdrop
    ; floating diamond above the logo
    mov  eax, frameCount
    shr  eax, 3
    and  eax, 7
    cmp  eax, 4
    jb   @F
    neg  eax
    add  eax, 8
@@: add  eax, 34
    INVOKE DrawSpriteEx, SPR_DIAMOND, 296, eax, 3, 0FFFFFFFFh, 0
    INVOKE DrawLogo, 96, 6
    mTextC 150, 1 OR TXT_SHADOW, COL_MUTED, "THE PERFECT HEIST - WRITTEN IN PURE X86 ASSEMBLY"
    call Blink
    test eax, eax
    jz   @F
    mTextC 205, 2 OR TXT_SHADOW, COL_WHITE, "PRESS ENTER"
@@: INVOKE FillRect, 0, 334, SCREEN_W, 26, 0C0000000h
    mTextC 340, 1, COL_MUTED, "COAL SEMESTER PROJECT  -  MASM + IRVINE32 + SDL2"
    INVOKE FadeIn

    call ConfirmHit
    test eax, eax
    jz   noStart
    mPlay SFX_SELECT
    INVOKE Game_SetState, ST_MENU
    ret
noStart:
    INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   @F
    INVOKE Game_SetState, ST_QUIT
@@: ret
UI_Title ENDP

;==============================================================================
; MAIN MENU
;==============================================================================
UI_Menu PROC USES ebx esi edi
    INVOKE DrawBackdrop
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, 70000000h
    INVOKE DrawLogo, 30, 5
    INVOKE UI_DrawPanel, 220, 92, 200, 196

    ; ---- items of the 2-D string array ----
    xor  ebx, ebx
itemLoop:
    mov  esi, ebx
    shl  esi, 4                             ; row * MENU_W (16)
    add  esi, OFFSET menuItems
    mov  edi, ebx
    imul edi, 25
    add  edi, 108                           ; y of this item
    mov  edx, COL_MUTED
    cmp  ebx, menuIndex
    jne  drawItem
    ; highlight bar + arrow for the selected item
    mov  eax, edi
    sub  eax, 5
    INVOKE FillRect, 228, eax, 184, 23, 403EF0E6h
    lea  eax, [edi - 5]                     ; EAX was changed by the call
    INVOKE FillRect, 228, eax, 3, 23, COL_CYAN
    mText 238, edi, 2, COL_CYAN, "}"
    mov  edx, COL_WHITE
drawItem:
    push edx
    INVOKE TextWidth, esi, 2
    mov  ecx, SCREEN_W
    sub  ecx, eax
    sar  ecx, 1
    pop  edx
    INVOKE DrawText, esi, ecx, edi, 2 OR TXT_SHADOW, edx
    inc  ebx
    cmp  ebx, MENU_COUNT
    jb   itemLoop

    mTextC 300, 1, COL_DIM, "^ | MOVE     ENTER SELECT     M MUTE     ESC BACK"
    mov  eax, unlockedLevels
    INVOKE StrCopy, ADDR lineBuf, ADDR strLevel
    INVOKE IntToStr, unlockedLevels, ADDR numBuf
    INVOKE StrCat, ADDR lineBuf, ADDR numBuf
    mText 8, 346, 1, COL_DIM, "PROGRESS:"
    INVOKE DrawText, ADDR lineBuf, 68, 346, 1, COL_MUTED
    mText 556, 346, 1, COL_DIM, "VERSION 1.0"
    INVOKE FadeIn

    INVOKE NavMenu, MENU_COUNT
    INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   @F
    INVOKE Game_SetState, ST_TITLE
    ret
@@: call ConfirmHit
    test eax, eax
    jz   done
    mPlay SFX_SELECT
    mov  eax, menuIndex
    cmp  eax, 0
    jne  @F
    INVOKE Game_StartLevel, 1
    ret
@@: cmp  eax, 1
    jne  @F
    INVOKE Game_StartLevel, unlockedLevels
    ret
@@: cmp  eax, 2
    jne  @F
    INVOKE Game_SetState, ST_LEVELSEL
    ret
@@: cmp  eax, 3
    jne  @F
    INVOKE Game_StartLevel, LEVEL_RANDOM
    ret
@@: cmp  eax, 4
    jne  @F
    mov  lastRank, MAX_SCORES
    INVOKE Game_SetState, ST_SCORES
    ret
@@: cmp  eax, 5
    jne  @F
    INVOKE Game_SetState, ST_HELP
    ret
@@: INVOKE Game_SetState, ST_QUIT
done:
    ret
UI_Menu ENDP

;==============================================================================
; LEVEL SELECT : four cards, locked ones are dimmed
;==============================================================================
UI_LevelSelect PROC USES ebx esi edi
    LOCAL cardX:SDWORD, cardY:SDWORD, locked:DWORD
    INVOKE DrawBackdrop
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, 90000000h
    mTextC 30, 3 OR TXT_SHADOW, COL_WHITE, "SELECT TARGET"
    mTextC 60, 1, COL_MUTED, "FINISH A HEIST TO UNLOCK THE NEXT ONE"

    xor  ebx, ebx
cardLoop:
    mov  eax, ebx
    imul eax, 148
    add  eax, 30
    mov  cardX, eax
    mov  cardY, 100
    xor  eax, eax
    lea  ecx, [ebx + 1]
    cmp  ecx, unlockedLevels
    seta al                                 ; SETcc: locked = level > unlocked
    mov  locked, eax
    cmp  ebx, menuIndex
    jne  @F
    sub  cardY, 6                           ; selected card is lifted
@@: INVOKE UI_DrawPanel, cardX, cardY, 136, 176
    cmp  ebx, menuIndex
    jne  @F
    INVOKE DrawRect, cardX, cardY, 136, 176, COL_CYAN
    mov  eax, cardX
    inc  eax
    mov  ecx, cardY
    inc  ecx
    INVOKE DrawRect, eax, ecx, 134, 174, COL_CYAN
@@:
    ; "LEVEL n"
    mov  eax, cardX
    add  eax, 12
    mov  ecx, cardY
    add  ecx, 12
    INVOKE DrawText, ADDR strLevel, eax, ecx, 1, COL_AMBER
    mov  eax, cardX
    add  eax, 48
    mov  ecx, cardY
    add  ecx, 12
    lea  edx, [ebx + 1]
    INVOKE DrawNum, edx, eax, ecx, 1, COL_AMBER
    ; icon (scale 4 = 64 px)
    mov  esi, lvlIcons[ebx*4]
    mov  eax, cardX
    add  eax, 36
    mov  ecx, cardY
    add  ecx, 34
    mov  edx, 0FFFFFFFFh
    cmp  locked, 0
    je   @F
    mov  edx, 0FF303850h
@@: INVOKE DrawSpriteEx, esi, eax, ecx, 4, edx, 0
    ; name from the 2-D table
    mov  esi, ebx
    shl  esi, 4
    add  esi, OFFSET lvlNames
    INVOKE TextWidth, esi, 1
    mov  ecx, 136
    sub  ecx, eax
    sar  ecx, 1
    add  ecx, cardX
    mov  edx, cardY
    add  edx, 110
    mov  edi, COL_WHITE
    cmp  locked, 0
    je   @F
    mov  edi, COL_DIM
@@: INVOKE DrawText, esi, ecx, edx, 1 OR TXT_SHADOW, edi
    ; difficulty: ebx+1 filled stars out of 4
    xor  edi, edi
diffLoop:
    mov  eax, edi
    shl  eax, 4                             ; 16 px per star (SHL = *16)
    add  eax, cardX
    add  eax, 36
    mov  ecx, cardY
    add  ecx, 128
    mov  edx, SPR_STAR0
    cmp  edi, ebx
    ja   @F
    mov  edx, SPR_STAR
@@: INVOKE DrawSprite, edx, eax, ecx, 0
    inc  edi
    cmp  edi, 4
    jb   diffLoop
    ; status line
    mov  eax, cardX
    add  eax, 12
    mov  ecx, cardY
    add  ecx, 154
    cmp  locked, 0
    je   open
    INVOKE FillRect, eax, ecx, 112, 12, 60FF4D5Eh
    mov  eax, cardX
    add  eax, 50
    mov  ecx, cardY                         ; ECX was changed by FillRect
    add  ecx, 157
    mText eax, ecx, 1, COL_WHITE, "LOCKED"
    jmp  nextCard
open:
    INVOKE FillRect, eax, ecx, 112, 12, 503DDC84h
    mov  eax, cardX
    add  eax, 41
    mov  ecx, cardY                         ; ECX was changed by FillRect
    add  ecx, 157
    mText eax, ecx, 1, COL_WHITE, "AVAILABLE"
nextCard:
    inc  ebx
    cmp  ebx, NUM_LEVELS
    jb   cardLoop

    mTextC 320, 1, COL_DIM, "{ } CHOOSE     ENTER START     ESC BACK"
    INVOKE FadeIn

    ; ---- input: LEFT / RIGHT ----
    INVOKE KeyHit, SC_LEFT
    mov  ebx, eax
    INVOKE KeyHit, SC_A
    or   eax, ebx
    jz   @F
    cmp  menuIndex, 0
    je   @F
    dec  menuIndex
    mPlay SFX_MENU
@@: INVOKE KeyHit, SC_RIGHT
    mov  ebx, eax
    INVOKE KeyHit, SC_D
    or   eax, ebx
    jz   @F
    cmp  menuIndex, NUM_LEVELS - 1
    jae  @F
    inc  menuIndex
    mPlay SFX_MENU
@@: INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   @F
    INVOKE Game_SetState, ST_MENU
    ret
@@: call ConfirmHit
    test eax, eax
    jz   done
    mov  eax, menuIndex
    inc  eax
    cmp  eax, unlockedLevels
    jbe  @F
    mPlay SFX_FAIL
    ret
@@: mPlay SFX_SELECT
    INVOKE Game_StartLevel, eax
done:
    ret
UI_LevelSelect ENDP

;==============================================================================
; MISSION BRIEFING : typewriter text + blueprint of the level
;==============================================================================
DrawMiniMap PROC USES ebx esi edi ox:SDWORD, oy:SDWORD
    LOCAL tx:DWORD, ty:DWORD
    xor  esi, esi                           ; tile index
    mov  ty, 0
rowLoop:
    mov  tx, 0
colLoop:
    movzx eax, levelMap[esi]
    mov  edx, mapColors[eax*4]
    mov  eax, tx
    lea  eax, [eax + eax*4]                 ; *5 pixels per tile
    add  eax, ox
    mov  ecx, ty
    lea  ecx, [ecx + ecx*4]
    add  ecx, oy
    mov  ebx, eax
    mov  edi, ecx
    INVOKE FillRect, ebx, edi, 5, 5, edx
    ; items: diamond white, keycards in their colour, loot gold
    movzx eax, itemMap[esi]
    test eax, eax
    jz   nextTile
    mov  edx, COL_GOLD
    cmp  eax, I_DIAMOND
    jne  @F
    mov  edx, COL_WHITE
@@: cmp  eax, I_KEY_Y
    ja   @F
    mov  edx, keyTints[eax*4 - 4]
@@: inc  ebx
    inc  edi
    INVOKE FillRect, ebx, edi, 3, 3, edx
nextTile:
    inc  esi
    inc  tx
    cmp  tx, MAP_W
    jb   colLoop
    inc  ty
    cmp  ty, MAP_H
    jb   rowLoop

    ; start position
    mov  eax, startTX
    lea  eax, [eax + eax*4]
    add  eax, ox
    mov  ecx, startTY
    lea  ecx, [ecx + ecx*4]
    add  ecx, oy
    INVOKE FillRect, eax, ecx, 5, 5, COL_CYAN
    ; guards
    xor  ebx, ebx
    mov  esi, OFFSET guards
guardLoop:
    cmp  ebx, guardCount
    jae  cams
    ASSUME esi:PTR GUARD
    mov  eax, [esi].px
    lea  eax, [eax + eax*4]
    sar  eax, TILE_SHIFT
    add  eax, ox
    mov  ecx, [esi].py
    lea  ecx, [ecx + ecx*4]
    sar  ecx, TILE_SHIFT
    add  ecx, oy
    ASSUME esi:NOTHING
    INVOKE FillRect, eax, ecx, 5, 5, COL_RED
    add  esi, SIZEOF GUARD
    inc  ebx
    jmp  guardLoop
cams:
    xor  ebx, ebx
    mov  esi, OFFSET cameras
camLoop:
    cmp  ebx, cameraCount
    jae  done
    ASSUME esi:PTR CAMERA
    mov  eax, [esi].tx
    lea  eax, [eax + eax*4]
    add  eax, ox
    mov  ecx, [esi].ty
    lea  ecx, [ecx + ecx*4]
    add  ecx, oy
    ASSUME esi:NOTHING
    add  eax, 1
    add  ecx, 1
    INVOKE FillRect, eax, ecx, 3, 3, COL_AMBER
    add  esi, SIZEOF CAMERA
    inc  ebx
    jmp  camLoop
done:
    ret
DrawMiniMap ENDP

UI_Brief PROC USES ebx esi edi
    LOCAL budget:SDWORD, ly:SDWORD
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, COL_BG
    ; subtle blueprint grid in the background
    xor  ebx, ebx
gridL:
    INVOKE FillRect, ebx, 0, 1, SCREEN_H, 0FF0A0E1Eh
    add  ebx, 20
    cmp  ebx, SCREEN_W
    jb   gridL
    xor  ebx, ebx
gridR:
    INVOKE FillRect, 0, ebx, SCREEN_W, 1, 0FF0A0E1Eh
    add  ebx, 20
    cmp  ebx, SCREEN_H
    jb   gridR

    ; ---------- left: dossier ----------
    INVOKE UI_DrawPanel, 8, 16, 404, 300
    mText 20, 28, 1, COL_AMBER, "MISSION BRIEFING  //  CLASSIFIED"
    INVOKE DrawText, ADDR levelName, 20, 46, 2 OR TXT_SHADOW, COL_WHITE
    INVOKE FillRect, 20, 66, 380, 1, COL_LINE

    ; typewriter: stateTimer characters are visible in total
    mov  eax, stateTimer
    shl  eax, 1                             ; 2 characters per frame
    mov  budget, eax
    mov  ly, 78
    xor  ebx, ebx
lineLoop:
    cmp  ebx, briefLines
    jae  linesDone
    cmp  budget, 0
    jle  linesDone
    mov  esi, ebx
    shl  esi, 6                             ; * BRIEF_LEN (64)
    add  esi, OFFSET levelBrief
    INVOKE Str_length, esi
    mov  edi, eax
    mov  eax, budget
    cmp  eax, edi
    cmova eax, edi                          ; show min(budget, length)
    INVOKE DrawTextLen, esi, eax, 20, ly, 1, COL_TEXT
    sub  budget, edi
    add  ly, 14
    inc  ebx
    jmp  lineLoop
linesDone:
    ; blinking cursor while typing
    cmp  budget, 0
    jg   objectives
    call Blink
    test eax, eax
    jz   objectives
    INVOKE FillRect, 20, ly, 5, 7, COL_CYAN

objectives:
    mText 20, 150, 1, COL_AMBER, "OBJECTIVES"
    mText 20, 166, 1, COL_TEXT, "} STEAL THE DIAMOND FROM THE VAULT"
    mText 20, 180, 1, COL_TEXT, "} HACK THE TERMINAL TO OPEN VAULT DOORS"
    mText 20, 194, 1, COL_TEXT, "} ESCAPE THROUGH THE GREEN EXIT"
    mText 20, 208, 1, COL_MUTED, "} BONUS: NEVER BE SEEN, BEAT THE PAR TIME"

    INVOKE FillRect, 20, 228, 380, 1, COL_LINE
    mText 20, 240, 1, COL_MUTED, "PAR TIME"
    mov  eax, parSeconds
    imul eax, FPS
    INVOKE TimeToStr, eax, ADDR timeBuf
    INVOKE DrawText, ADDR timeBuf, 20, 252, 2, COL_WHITE
    mText 130, 240, 1, COL_MUTED, "GUARDS"
    INVOKE DrawNum, guardCount, 130, 252, 2, COL_RED
    mText 210, 240, 1, COL_MUTED, "CAMERAS"
    INVOKE DrawNum, cameraCount, 210, 252, 2, COL_AMBER
    mText 290, 240, 1, COL_MUTED, "LOOT"
    INVOKE DrawText, ADDR strDollar, 290, 252, 2, COL_GOLD
    INVOKE DrawNum, lootInLevel, 302, 252, 2, COL_GOLD
    mText 20, 284, 1, COL_DIM, "TIP: HOLD SHIFT TO SNEAK. GUARDS HEAR FOOTSTEPS."

    ; ---------- right: blueprint ----------
    INVOKE UI_DrawPanel, 420, 16, 212, 300
    mText 432, 28, 1, COL_CYAN, "BLUEPRINT"
    INVOKE FillRect, 424, 44, 204, 104, 0FF060A18h
    INVOKE DrawMiniMap, 426, 46
    ; legend
    INVOKE FillRect, 432, 164, 6, 6, COL_CYAN
    mText 444, 164, 1, COL_TEXT, "YOU"
    INVOKE FillRect, 432, 180, 6, 6, COL_RED
    mText 444, 180, 1, COL_TEXT, "GUARD"
    INVOKE FillRect, 432, 196, 6, 6, COL_AMBER
    mText 444, 196, 1, COL_TEXT, "CAMERA"
    INVOKE FillRect, 432, 212, 6, 6, COL_WHITE
    mText 444, 212, 1, COL_TEXT, "DIAMOND"
    INVOKE FillRect, 528, 164, 6, 6, COL_GREEN
    mText 540, 164, 1, COL_TEXT, "EXIT"
    INVOKE FillRect, 528, 180, 6, 6, COL_GOLD
    mText 540, 180, 1, COL_TEXT, "LOOT"
    INVOKE FillRect, 528, 196, 6, 6, 0FFFF2040h
    mText 540, 196, 1, COL_TEXT, "LASER"
    INVOKE FillRect, 528, 212, 6, 6, COL_CYAN
    mText 540, 212, 1, COL_TEXT, "TERMINAL"
    INVOKE DrawSpriteEx, SPR_DIAMOND, 502, 240, 3, 0FFFFFFFFh, 0

    call Blink
    test eax, eax
    jz   @F
    mTextC 330, 2 OR TXT_SHADOW, COL_WHITE, "ENTER - START MISSION"
@@: mText 8, 350, 1, COL_DIM, "ESC - ABORT"
    INVOKE FadeIn

    INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   @F
    INVOKE Game_SetState, ST_MENU
    ret
@@: call ConfirmHit
    test eax, eax
    jz   done
    cmp  stateTimer, 10                     ; ignore the ENTER that opened this
    jb   done
    mPlay SFX_SELECT
    INVOKE Game_SetState, ST_PLAY
done:
    ret
UI_Brief ENDP

;==============================================================================
; PAUSE
;==============================================================================
RestartLevel PROC
    INVOKE Game_StartLevel, currentLevel
    cmp  gameState, ST_BRIEF
    jne  @F
    INVOKE Game_SetState, ST_PLAY           ; skip the briefing on a retry
@@: ret
RestartLevel ENDP

UI_Pause PROC USES ebx esi edi
    INVOKE Dim, 0A0h
    INVOKE UI_DrawPanel, 210, 96, 220, 160
    mTextC 112, 3 OR TXT_SHADOW, COL_WHITE, "PAUSED"
    xor  ebx, ebx
itemL:
    mov  esi, ebx
    shl  esi, 4
    add  esi, OFFSET pauseItems
    mov  edi, ebx
    imul edi, 26
    add  edi, 156
    mov  edx, COL_MUTED
    cmp  ebx, menuIndex
    jne  @F
    mov  eax, edi
    sub  eax, 5
    INVOKE FillRect, 218, eax, 204, 23, 403EF0E6h
    mov  edx, COL_WHITE
@@: push edx
    INVOKE TextWidth, esi, 2
    mov  ecx, SCREEN_W
    sub  ecx, eax
    sar  ecx, 1
    pop  edx
    INVOKE DrawText, esi, ecx, edi, 2, edx
    inc  ebx
    cmp  ebx, 3
    jb   itemL
    mTextC 268, 1, COL_MUTED, "P / ESC - RESUME"

    INVOKE NavMenu, 3
    INVOKE KeyHit, SC_ESCAPE
    mov  ebx, eax
    INVOKE KeyHit, SC_P
    or   eax, ebx
    jnz  resume
    call ConfirmHit
    test eax, eax
    jz   done
    mPlay SFX_SELECT
    cmp  menuIndex, 0
    je   resume
    cmp  menuIndex, 1
    jne  toMenu
    call RestartLevel
    ret
toMenu:
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 0
    ENDIF
    INVOKE Game_SetState, ST_MENU
    ret
resume:
    INVOKE Game_SetState, ST_PLAY
done:
    ret
UI_Pause ENDP

;==============================================================================
; BUSTED
;==============================================================================
UI_Busted PROC
    ; pulsing red overlay
    mov  eax, frameCount
    and  eax, 31
    cmp  eax, 16
    jb   @F
    neg  eax
    add  eax, 32
@@: shl  eax, 2
    add  eax, 80h
    shl  eax, 24
    or   eax, 00300008h
    INVOKE FillRect, 0, 0, SCREEN_W, SCREEN_H, eax

    ; the title slams in: scale 12 shrinking to 8 during the first frames
    mov  ecx, 8
    sub  ecx, stateTimer
    jge  @F
    xor  ecx, ecx
@@: shr  ecx, 1
    add  ecx, 8                             ; scale = 8 .. 12
    mov  eax, ecx
    imul eax, 7
    neg  eax
    add  eax, 140                           ; keep it centred vertically
    push ecx
    push eax
    add  eax, 4
    INVOKE DrawTextC, ADDR szBusted, eax, ecx, 0FF5A0010h
    pop  eax
    pop  ecx
    INVOKE DrawTextC, ADDR szBusted, eax, ecx, COL_RED
    mTextC 186, 2 OR TXT_SHADOW, COL_WHITE, "SECURITY CAUGHT YOU"

    INVOKE UI_DrawPanel, 220, 214, 200, 60
    mText 236, 226, 1, COL_MUTED, "TIME"
    INVOKE TimeToStr, levelFrames, ADDR timeBuf
    INVOKE DrawText, ADDR timeBuf, 236, 240, 2, COL_WHITE
    mText 330, 226, 1, COL_MUTED, "LOOT LOST"
    INVOKE DrawText, ADDR strDollar, 330, 240, 2, COL_GOLD
    INVOKE DrawNum, plLoot, 342, 240, 2, COL_GOLD

    cmp  stateTimer, 40
    jb   done
    mTextC 300, 1 OR TXT_SHADOW, COL_WHITE, "R / ENTER - TRY AGAIN       ESC - MAIN MENU"
    INVOKE KeyHit, SC_R
    mov  ecx, eax
    push ecx
    call ConfirmHit
    pop  ecx
    or   eax, ecx
    jz   @F
    mPlay SFX_SELECT
    call RestartLevel
    ret
@@: INVOKE KeyHit, SC_ESCAPE
    test eax, eax
    jz   done
    INVOKE Game_SetState, ST_MENU
done:
    ret
UI_Busted ENDP


;==============================================================================
; MISSION COMPLETE
;==============================================================================
StatLine PROC pLabel:PTR BYTE, v:SDWORD, y:SDWORD, col:DWORD
    INVOKE DrawText, pLabel, 186, y, 1, COL_MUTED
    INVOKE DrawNumR, v, 454, y, 1, col
    ret
StatLine ENDP

.data
lblLoot     BYTE "LOOT COLLECTED",0
lblDiamond  BYTE "DIAMOND",0
lblAlarms   BYTE "ALARMS TRIGGERED",0
lblSpotted  BYTE "TIMES SPOTTED",0
lblTime     BYTE "TIME",0
lblBonus    BYTE "TIME BONUS",0
lblStealth  BYTE "STEALTH MULTIPLIER  %",0
rank3       BYTE "GHOST - A PERFECT HEIST",0
rank2       BYTE "PROFESSIONAL",0
rank1       BYTE "LOUD, BUT RICH",0
rankTab     DWORD rank1, rank2, rank3
.code

UI_Complete PROC USES ebx esi edi
    LOCAL shown:DWORD, sx:SDWORD
    INVOKE Dim, 0B0h
    INVOKE UI_DrawPanel, 160, 30, 320, 296
    mTextC 44, 2 OR TXT_SHADOW, COL_GREEN, "MISSION COMPLETE"
    INVOKE DrawTextC, ADDR levelName, 64, 1, COL_MUTED

    ; ---- stars appear one after another ----
    xor  ebx, ebx
starL:
    mov  eax, ebx
    imul eax, 15
    add  eax, 20                            ; frame when this star appears
    cmp  stateTimer, eax
    jb   nextStar
    jne  @F
    cmp  ebx, finalStars
    jae  @F
    mPlay SFX_KEY
@@: mov  eax, ebx
    imul eax, 60
    add  eax, 236
    mov  sx, eax
    mov  esi, SPR_STAR0
    cmp  ebx, finalStars
    jae  @F
    mov  esi, SPR_STAR
@@: INVOKE DrawSpriteEx, esi, sx, 80, 3, 0FFFFFFFFh, 0
nextStar:
    inc  ebx
    cmp  ebx, 3
    jb   starL

    mov  eax, finalStars
    dec  eax
    mClamp eax, 0, 2
    mov  eax, rankTab[eax*4]
    INVOKE DrawTextC, eax, 136, 1 OR TXT_SHADOW, COL_GOLD

    INVOKE FillRect, 180, 152, 280, 1, COL_LINE
    INVOKE StatLine, ADDR lblLoot, plLoot, 162, COL_GOLD
    INVOKE StatLine, ADDR lblDiamond, 5000, 178, COL_WHITE
    INVOKE StatLine, ADDR lblAlarms, alarmCount, 194, COL_RED
    INVOKE StatLine, ADDR lblSpotted, timesSpotted, 210, COL_AMBER
    INVOKE DrawText, ADDR lblTime, 186, 226, 1, COL_MUTED
    INVOKE TimeToStr, levelFrames, ADDR timeBuf
    INVOKE TextWidth, ADDR timeBuf, 1
    mov  ecx, 454
    sub  ecx, eax
    INVOKE DrawText, ADDR timeBuf, ecx, 226, 1, COL_WHITE
    INVOKE StatLine, ADDR lblBonus, timeBonus, 242, COL_GREEN
    INVOKE StatLine, ADDR lblStealth, stealthPct, 258, COL_CYAN
    INVOKE FillRect, 180, 272, 280, 1, COL_LINE

    ; ---- score counts up: shown = score * t / 60 ----
    mov  eax, stateTimer
    sub  eax, 60
    jge  @F
    xor  eax, eax
@@: cmp  eax, 60
    jbe  @F
    mov  eax, 60
@@: mul  finalScore
    mov  ecx, 60
    div  ecx
    mov  shown, eax
    mText 186, 280, 2, COL_WHITE, "SCORE"
    INVOKE DrawNumR, shown, 454, 280, 2 OR TXT_SHADOW, COL_CYAN

    cmp  stateTimer, 60
    jb   done
    call Blink
    test eax, eax
    jz   @F
    mTextC 308, 1, COL_WHITE, "ENTER - CONTINUE"
@@: call ConfirmHit
    test eax, eax
    jz   done
    mPlay SFX_SELECT
    INVOKE Scores_Rank, finalScore
    cmp  eax, MAX_SCORES
    jae  noRecord
    INVOKE Game_SetState, ST_NAME
    ret
noRecord:
    mov  lastRank, MAX_SCORES
    mov  eax, currentLevel
    cmp  eax, NUM_LEVELS
    jae  @F
    inc  eax
    INVOKE Game_StartLevel, eax
    ret
@@: INVOKE Game_SetState, ST_SCORES
done:
    ret
UI_Complete ENDP

;==============================================================================
; NAME ENTRY  (new high score)
;==============================================================================
UI_NameEntry PROC USES ebx esi edi
    INVOKE DrawBackdrop
    INVOKE Dim, 90h
    INVOKE UI_DrawPanel, 170, 70, 300, 210
    mTextC 88, 3 OR TXT_SHADOW, COL_GOLD, "NEW RECORD!"
    INVOKE IntToStr, finalScore, ADDR numBuf
    INVOKE DrawTextC, ADDR numBuf, 124, 3, COL_CYAN
    mTextC 162, 1, COL_MUTED, "ENTER YOUR NAME FOR THE HALL OF FAME"

    ; input box
    INVOKE FillRect, 220, 182, 200, 30, 0FF060A18h
    INVOKE DrawRect, 220, 182, 200, 30, COL_CYAN
    INVOKE DrawText, ADDR playerName, 232, 190, 2, COL_WHITE
    call Blink
    test eax, eax
    jz   @F
    INVOKE TextWidth, ADDR playerName, 2
    add  eax, 234
    INVOKE DrawText, ADDR strCursor, eax, 190, 2, COL_CYAN
@@: mTextC 236, 1, COL_DIM, "A-Z 0-9   BACKSPACE DELETE   ENTER SAVE"

    ; ---- typing ----
    INVOKE Str_length, ADDR playerName
    mov  ebx, eax                           ; current length
    INVOKE KeyHit, SC_BACKSPACE
    test eax, eax
    jz   noBack
    test ebx, ebx
    jz   noBack
    dec  ebx
    mov  playerName[ebx], 0
    jmp  typed
noBack:
    mov  eax, lastChar
    test eax, eax
    jz   typed
    cmp  ebx, NAME_LEN - 1
    jae  typed
    cmp  eax, ' '
    je   accept
    cmp  eax, '0'
    jb   typed
    cmp  eax, '9'
    jbe  accept
    cmp  eax, 'a'
    jb   typed
    cmp  eax, 'z'
    ja   typed
    and  eax, 0DFh                          ; to upper case (clear bit 5)
accept:
    mov  playerName[ebx], al
    mov  playerName[ebx + 1], 0
    mPlay SFX_TICK
typed:
    INVOKE KeyHit, SC_RETURN
    mov  ecx, eax
    push ecx
    INVOKE KeyHit, SC_KP_ENTER
    pop  ecx
    or   eax, ecx
    jz   done
    cmp  playerName, 0
    jne  @F
    INVOKE StrCopy, ADDR playerName, ADDR defName
@@: INVOKE Scores_Insert, ADDR playerName, finalScore, currentLevel, finalStars
    mov  lastRank, eax
    mPlay SFX_SELECT
    INVOKE Game_SetState, ST_SCORES
done:
    ret
UI_NameEntry ENDP

;==============================================================================
; HALL OF FAME
;==============================================================================
UI_Scores PROC USES ebx esi edi
    LOCAL rowY:SDWORD
    INVOKE DrawBackdrop
    INVOKE Dim, 0A0h
    INVOKE UI_DrawPanel, 100, 20, 440, 310
    mTextC 34, 3 OR TXT_SHADOW, COL_GOLD, "HALL OF FAME"
    mText 120, 70, 1, COL_DIM, "RANK"
    mText 160, 70, 1, COL_DIM, "NAME"
    mText 290, 70, 1, COL_DIM, "LEVEL"
    mText 350, 70, 1, COL_DIM, "STARS"
    mText 488, 70, 1, COL_DIM, "SCORE"
    INVOKE FillRect, 116, 82, 408, 1, COL_LINE

    cmp  hiCount, 0
    jne  table
    mTextC 170, 1, COL_MUTED, "NO HEISTS YET - GO STEAL SOMETHING!"
    jmp  footer
table:
    xor  ebx, ebx
    mov  esi, OFFSET hiScores
rowLoop:
    cmp  ebx, hiCount
    jae  footer
    mov  eax, ebx
    imul eax, 22
    add  eax, 90
    mov  rowY, eax
    ; highlight the record that was just added
    cmp  ebx, lastRank
    jne  @F
    mov  eax, rowY
    sub  eax, 4
    INVOKE FillRect, 112, eax, 416, 20, 403EF0E6h
@@: mov  edi, COL_TEXT
    cmp  ebx, 0
    jne  @F
    mov  edi, COL_GOLD                      ; number one is golden
@@: lea  eax, [ebx + 1]
    INVOKE DrawNum, eax, 124, rowY, 1, edi
    ASSUME esi:PTR HISCORE
    lea  eax, [esi].pname
    INVOKE DrawText, eax, 160, rowY, 1, edi
    mov  eax, [esi].level
    cmp  eax, LEVEL_RANDOM
    jne  @F
    INVOKE DrawText, ADDR strRandom, 296, rowY, 1, COL_MUTED
    jmp  starsCol
@@: INVOKE DrawNum, eax, 302, rowY, 1, COL_MUTED
starsCol:
    ; three small stars, filled ones first
    push ebx
    xor  ebx, ebx
sL: mov  eax, ebx
    shl  eax, 4                             ; 16 px per star
    add  eax, 346
    mov  ecx, rowY
    sub  ecx, 4
    mov  edx, SPR_STAR0
    cmp  ebx, [esi].stars
    jae  @F
    mov  edx, SPR_STAR
@@: INVOKE DrawSprite, edx, eax, ecx, 0
    inc  ebx
    cmp  ebx, 3
    jb   sL
    pop  ebx
    INVOKE DrawNumR, [esi].score, 520, rowY, 1, COL_CYAN
    ASSUME esi:NOTHING
    add  esi, SIZEOF HISCORE
    inc  ebx
    jmp  rowLoop

footer:
    mTextC 316, 1, COL_DIM, "SORTED WITH QUICKSORT  -  RANKED WITH BINARY SEARCH"
    mTextC 344, 1, COL_MUTED, "ENTER / ESC - CONTINUE"
    INVOKE FadeIn

    INVOKE KeyHit, SC_ESCAPE
    mov  ebx, eax
    call ConfirmHit
    or   eax, ebx
    jz   done
    mPlay SFX_SELECT
    ; after a finished campaign level continue with the next one
    cmp  prevState, ST_NAME
    jne  toMenu
    mov  eax, currentLevel
    cmp  eax, NUM_LEVELS
    jae  toMenu
    inc  eax
    INVOKE Game_StartLevel, eax
    ret
toMenu:
    INVOKE Game_SetState, ST_MENU
done:
    ret
UI_Scores ENDP

;==============================================================================
; HOW TO PLAY
;==============================================================================
UI_Help PROC USES ebx
    INVOKE DrawBackdrop
    INVOKE Dim, 0B0h
    INVOKE UI_DrawPanel, 40, 20, 560, 316
    mTextC 32, 3 OR TXT_SHADOW, COL_WHITE, "HOW TO PLAY"

    mText 60, 70, 1, COL_AMBER, "CONTROLS"
    mText 60, 88, 1, COL_CYAN, "WASD / ARROWS"
    mText 160, 88, 1, COL_TEXT, "MOVE"
    mText 60, 102, 1, COL_CYAN, "SHIFT"
    mText 160, 102, 1, COL_TEXT, "SNEAK (SILENT)"
    mText 60, 116, 1, COL_CYAN, "E"
    mText 160, 116, 1, COL_TEXT, "HIDE / HACK / USE"
    mText 60, 130, 1, COL_CYAN, "Q"
    mText 160, 130, 1, COL_TEXT, "THROW A CAN"
    mText 60, 144, 1, COL_CYAN, "P / ESC"
    mText 160, 144, 1, COL_TEXT, "PAUSE"
    mText 60, 158, 1, COL_CYAN, "M"
    mText 160, 158, 1, COL_TEXT, "MUTE SOUND"
    mText 60, 172, 1, COL_CYAN, "F12"
    mText 160, 172, 1, COL_TEXT, "SCREENSHOT"
    mText 60, 186, 1, COL_CYAN, "F3"
    mText 160, 186, 1, COL_TEXT, "DEBUG: GUARD PATHS"

    mText 330, 70, 1, COL_AMBER, "THE HEIST"
    INVOKE DrawSprite, SPR_KEYCARD, 330, 84, 0
    mText 352, 89, 1, COL_TEXT, "KEYCARDS OPEN DOORS"
    INVOKE DrawSprite, SPR_LOCKER, 330, 104, 0
    mText 352, 109, 1, COL_TEXT, "HIDE IN LOCKERS"
    INVOKE DrawSprite, SPR_TERMINAL, 330, 124, 0
    mText 352, 129, 1, COL_TEXT, "HACK TERMINAL = OPEN VAULT"
    INVOKE DrawSprite, SPR_CAN, 330, 144, 0
    mText 352, 149, 1, COL_TEXT, "CANS DISTRACT GUARDS"
    INVOKE DrawSprite, SPR_CAMERA, 330, 164, 0
    mText 352, 169, 1, COL_TEXT, "CAMERAS RAISE THE ALARM"
    INVOKE DrawSprite, SPR_DIAMOND, 330, 184, 0
    mText 352, 189, 1, COL_TEXT, "GRAB IT, THEN RUN TO EXIT"

    INVOKE FillRect, 60, 212, 520, 1, COL_LINE
    mText 60, 224, 1, COL_AMBER, "BIT-LOCK HACKING"
    mText 60, 240, 1, COL_TEXT, "EVERY ROW IS A SCRAMBLED BYTE. ROTATE IT LEFT/RIGHT (ROL/ROR)"
    mText 60, 254, 1, COL_TEXT, "UNTIL IT MATCHES THE TARGET. ^ | CHOOSE THE ROW."
    mText 60, 276, 1, COL_AMBER, "GUARDS"
    mText 60, 292, 1, COL_TEXT, "YELLOW CONE = CALM. ORANGE = SUSPICIOUS. RED = CHASING YOU."
    mText 60, 306, 1, COL_TEXT, "THEY HEAR RUNNING FOOTSTEPS - SNEAK WHEN THEY ARE CLOSE."
    mTextC 344, 1, COL_MUTED, "ESC - BACK"
    INVOKE FadeIn

    INVOKE KeyHit, SC_ESCAPE
    mov  ebx, eax
    call ConfirmHit
    or   eax, ebx
    jz   @F
    INVOKE Game_SetState, ST_MENU
@@: ret
UI_Help ENDP

;==============================================================================
; HUD : top bar during the game
;==============================================================================
UI_DrawHUD PROC USES ebx esi edi
    LOCAL barW:DWORD, barCol:DWORD
    INVOKE FillRect, 0, 0, SCREEN_W, HUD_H, COL_PANEL
    INVOKE FillRect, 0, HUD_H - 2, SCREEN_W, 2, COL_LINE

    ; ---- left: level name + objective ----
    INVOKE DrawText, ADDR levelName, 8, 7, 1 OR TXT_SHADOW, COL_WHITE
    cmp  plHidden, 0
    je   @F
    mText 8, 23, 1, COL_CYAN, "HIDDEN IN A LOCKER"
    jmp  objDone
@@: cmp  plDiamond, 0
    je   @F
    call Blink
    mov  edx, COL_GREEN
    test eax, eax
    jz   exitMsg
    mov  edx, COL_WHITE
exitMsg:
    mText 8, 23, 1, edx, "} ESCAPE TO THE EXIT!"
    jmp  objDone
@@: mText 8, 23, 1, COL_AMBER, "} FIND THE DIAMOND"
objDone:

    ; ---- centre: mission timer (red when over par) ----
    INVOKE TimeToStr, levelFrames, ADDR timeBuf
    mov  esi, COL_WHITE
    mov  eax, parSeconds
    imul eax, FPS
    cmp  levelFrames, eax
    jbe  @F
    mov  esi, COL_RED
@@: INVOKE DrawTextC, ADDR timeBuf, 6, 2 OR TXT_SHADOW, esi
    mov  eax, parSeconds
    imul eax, FPS
    INVOKE TimeToStr, eax, ADDR lineBuf
    mText 292, 26, 1, COL_DIM, "PAR"
    INVOKE DrawText, ADDR lineBuf, 314, 26, 1, COL_DIM

    ; ---- alert meter ----
    cmp  alarmTimer, 0
    je   calm
    call Blink
    mov  edx, COL_RED
    test eax, eax
    jz   @F
    mov  edx, COL_WHITE
@@: mText 392, 7, 1, edx, "ALARM!"
    jmp  meter
calm:
    mText 392, 7, 1, COL_MUTED, "ALERT"
meter:
    INVOKE FillRect, 392, 20, 104, 10, 0FF060A18h
    INVOKE DrawRect, 392, 20, 104, 10, COL_LINE
    mov  eax, alertMeter
    mClamp eax, 0, 100
    mov  barW, eax
    ; colour: green < 34, amber < 67, red otherwise  (CMOVcc)
    mov  ecx, COL_GREEN
    mov  edx, COL_AMBER
    cmp  eax, 34
    cmovae ecx, edx
    mov  edx, COL_RED
    cmp  eax, 67
    cmovae ecx, edx
    mov  barCol, ecx
    cmp  barW, 0
    je   @F
    INVOKE FillRect, 394, 22, barW, 6, barCol
@@:
    ; ---- right: loot, diamond, keycards, cans ----
    INVOKE DrawSprite, SPR_CASH, 512, 2, 0
    INVOKE DrawText, ADDR strDollar, 530, 8, 1, COL_GOLD
    INVOKE DrawNum, plLoot, 538, 8, 1 OR TXT_SHADOW, COL_GOLD
    mov  edx, 50FFFFFFh
    cmp  plDiamond, 0
    je   @F
    mov  edx, 0FFFFFFFFh
@@: INVOKE DrawSpriteEx, SPR_DIAMOND, 512, 21, 1, edx, 0
    ; keycards: owned ones in colour, missing ones faded  (BT on plKeys)
    xor  ebx, ebx
keyL:
    mov  edx, keyTints[ebx*4]
    bt   plKeys, ebx
    jc   @F
    and  edx, 00FFFFFFh
    or   edx, 30000000h
@@: mov  eax, ebx
    imul eax, 13
    add  eax, 530
    INVOKE DrawSpriteEx, SPR_KEYCARD, eax, 21, 1, edx, 0
    inc  ebx
    cmp  ebx, 3
    jb   keyL
    INVOKE DrawSprite, SPR_CAN, 586, 21, 0
    INVOKE DrawText, ADDR strX, 603, 27, 1, COL_MUTED
    INVOKE DrawNum, plCans, 610, 27, 1, COL_WHITE
    ret
UI_DrawHUD ENDP

END
