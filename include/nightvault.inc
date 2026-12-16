;==============================================================================
; nightvault.inc  -  Shared header for every NIGHT VAULT module.
; Project : NIGHT VAULT - a stealth heist game in x86 assembly (MASM32)
; Course  : CEL324 Computer Organization & Assembly Language Lab
;           Bahria University, Islamabad
; Repo    : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Every .asm file starts with   INCLUDE nightvault.inc
; It pulls in Irvine32, the SDL2 prototypes, our macros, all constants,
; structures, the PROTOs of every module and EXTERNDEFs of shared globals.
;==============================================================================

INCLUDE Irvine32.inc            ; Irvine32 library (also sets .model flat,stdcall)
.686                            ; Pentium Pro+: enables CMOVcc (and SETcc, BT...)
.387                            ; x87 floating point unit instructions

INCLUDE sdl2.inc

;------------------------------------------------------------------------------
; Conditional-assembly switches (IF / ELSE / ENDIF)
;------------------------------------------------------------------------------
DEBUG_BUILD      EQU 1          ; 1 = F3 debug overlay (BFS paths) is assembled in
ENABLE_SOUND     EQU 1          ; 0 = build a silent version (no SDL_mixer calls)

;------------------------------------------------------------------------------
; Screen & map geometry
;------------------------------------------------------------------------------
SCREEN_W        EQU 640         ; logical resolution (pixel-art canvas)
SCREEN_H        EQU 360
WINDOW_W        EQU 1280        ; real window is the canvas scaled x2
WINDOW_H        EQU 720
TILE            EQU 16          ; one map tile = 16x16 pixels
TILE_SHIFT      EQU 4           ; pixel -> tile is  SHR 4  (divide by 16)
MAP_W           EQU 40          ; map is 40 x 20 tiles
MAP_H           EQU 20
MAP_SIZE        EQU MAP_W * MAP_H
HUD_H           EQU 40          ; top bar height, the map is drawn below it
MAP_PX_W        EQU MAP_W * TILE
MAP_PX_H        EQU MAP_H * TILE
FPS             EQU 60
FRAME_MS        EQU 16

;------------------------------------------------------------------------------
; Tile types (levelMap holds one BYTE per tile)
;------------------------------------------------------------------------------
T_FLOOR         EQU 0
T_WALL          EQU 1
T_CARPET        EQU 2
T_DESK          EQU 3
T_PLANT         EQU 4
T_SHELF         EQU 5
T_DOOR_R        EQU 6
T_DOOR_B        EQU 7
T_DOOR_Y        EQU 8
T_VAULTDOOR     EQU 9
T_EXIT          EQU 10
T_LOCKER        EQU 11
T_TERMINAL      EQU 12
T_LASER         EQU 13
T_OPENDOOR      EQU 14
T_VAULTFLOOR    EQU 15
T_COUNT         EQU 16

; tile property bits (tileFlags table)
TF_SOLID        EQU 1           ; cannot be walked through
TF_OPAQUE       EQU 2           ; blocks vision
TF_DOOR         EQU 4           ; a locked door

;------------------------------------------------------------------------------
; Items lying on the floor (itemMap, one BYTE per tile)
;------------------------------------------------------------------------------
I_NONE          EQU 0
I_KEY_R         EQU 1
I_KEY_B         EQU 2
I_KEY_Y         EQU 3
I_CASH          EQU 4
I_GOLD          EQU 5
I_DIAMOND       EQU 6
I_CAN           EQU 7           ; extra noise-maker can

; keycard bit numbers inside plKeys (used with BT / BTS)
KEY_RED         EQU 0
KEY_BLUE        EQU 1
KEY_YELLOW      EQU 2

;------------------------------------------------------------------------------
; Sprite ids inside the generated sprite atlas (16 sprites per atlas row)
;------------------------------------------------------------------------------
SPR_FLOOR       EQU 0
SPR_FLOOR2      EQU 1
SPR_CARPET      EQU 2
SPR_VAULTFLOOR  EQU 3
SPR_WALLTOP     EQU 4
SPR_WALLFACE    EQU 5
SPR_DESK        EQU 6
SPR_PLANT       EQU 7
SPR_SHELF       EQU 8
SPR_DOOR        EQU 9
SPR_DOOROPEN    EQU 10
SPR_VAULTDOOR   EQU 11
SPR_EXIT        EQU 12
SPR_LOCKER      EQU 13
SPR_TERMINAL    EQU 14
SPR_EMITTER     EQU 15
SPR_KEYCARD     EQU 16
SPR_CASH        EQU 17
SPR_GOLD        EQU 18
SPR_DIAMOND     EQU 19
SPR_PLAYER0     EQU 20
SPR_PLAYER1     EQU 21
SPR_GUARD0      EQU 22
SPR_GUARD1      EQU 23
SPR_CAMERA      EQU 24
SPR_CAN         EQU 25
SPR_STAR        EQU 26
SPR_STAR0       EQU 27
SPR_LOCKERHIDE  EQU 28
SPR_COUNT       EQU 29
ATLAS_W         EQU 256
ATLAS_H         EQU 32

;------------------------------------------------------------------------------
; Colours, 0AARRGGBBh
;------------------------------------------------------------------------------
COL_BG          EQU 0FF05070Fh
COL_PANEL       EQU 0FF0D1430h
COL_PANEL2      EQU 0FF141B3Ah
COL_LINE        EQU 0FF1F2B55h
COL_WHITE       EQU 0FFF2F4FFh
COL_TEXT        EQU 0FFDCE3FFh
COL_MUTED       EQU 0FF8A96C8h
COL_DIM         EQU 0FF56619Ah
COL_CYAN        EQU 0FF3EF0E6h
COL_AMBER       EQU 0FFFFB547h
COL_RED         EQU 0FFFF4D5Eh
COL_GREEN       EQU 0FF3DDC84h
COL_GOLD        EQU 0FFFFD15Ch
COL_BLUE        EQU 0FF4DA3FFh
COL_BLACK       EQU 0FF000000h

TXT_SHADOW      EQU 100h        ; OR this into a text scale to draw a drop shadow

;------------------------------------------------------------------------------
; Game states (screen state machine)
;------------------------------------------------------------------------------
ST_TITLE        EQU 0
ST_MENU         EQU 1
ST_LEVELSEL     EQU 2
ST_BRIEF        EQU 3
ST_PLAY         EQU 4
ST_PAUSE        EQU 5
ST_HACK         EQU 6
ST_BUSTED       EQU 7
ST_COMPLETE     EQU 8
ST_NAME         EQU 9
ST_SCORES       EQU 10
ST_HELP         EQU 11
ST_QUIT         EQU 12

; guard AI states
GS_PATROL       EQU 0           ; walking to the next waypoint
GS_WAIT         EQU 1           ; standing at a waypoint, looking around
GS_SUSPICIOUS   EQU 2           ; heard / glimpsed something  "?"
GS_INVESTIGATE  EQU 3           ; walking to the suspicious spot
GS_ALERT        EQU 4           ; chasing the player  "!"
GS_SEARCH       EQU 5           ; lost the player, searching last known spot

NUM_LEVELS      EQU 4           ; hand-made campaign levels (level1..4.txt)
LEVEL_RANDOM    EQU 99          ; procedurally generated "random heist"

MAX_GUARDS      EQU 8
MAX_WAYPOINTS   EQU 8
MAX_PATH        EQU 400
MAX_CAMERAS     EQU 6
MAX_PARTICLES   EQU 160
MAX_RINGS       EQU 8
MAX_SCORES      EQU 10
NAME_LEN        EQU 12
BRIEF_LINES     EQU 4
BRIEF_LEN       EQU 64

; vision parameters
GUARD_RANGE     EQU 96          ; pixels (6 tiles)
GUARD_FOV       EQU 35          ; half angle, degrees
CAM_RANGE       EQU 112
CAM_FOV         EQU 22

;------------------------------------------------------------------------------
; Sound effect ids
;------------------------------------------------------------------------------
SFX_STEP        EQU 0
SFX_PICKUP      EQU 1
SFX_KEY         EQU 2
SFX_DOOR        EQU 3
SFX_ALERT       EQU 4
SFX_HUH         EQU 5
SFX_TICK        EQU 6
SFX_HACKOK      EQU 7
SFX_FAIL        EQU 8
SFX_THROW       EQU 9
SFX_CLATTER     EQU 10
SFX_MENU        EQU 11
SFX_SELECT      EQU 12
SFX_WIN         EQU 13
SFX_BUSTED      EQU 14
SFX_ALARM       EQU 15
SFX_MUSIC       EQU 16
SFX_COUNT       EQU 17

;------------------------------------------------------------------------------
; Structures and unions
;------------------------------------------------------------------------------
; A colour can be seen as one DWORD or as its four bytes (little endian).
COLOR32 UNION
    argb    DWORD ?
    STRUCT
        blue    BYTE ?
        green   BYTE ?
        red     BYTE ?
        alpha   BYTE ?
    ENDS
COLOR32 ENDS

GUARD STRUCT
    px          SDWORD ?        ; top-left pixel position on the map
    py          SDWORD ?
    angle       SDWORD ?        ; facing direction in degrees (0 = right)
    goalAngle   SDWORD ?        ; direction it is turning towards
    state       DWORD ?         ; GS_xxx
    timer       DWORD ?         ; frames left in the current state
    suspicion   DWORD ?         ; 0..100, reaching 100 = ALERT
    speed       DWORD ?         ; pixels per frame
    wpCount     DWORD ?
    wpIndex     DWORD ?
    wpX         BYTE MAX_WAYPOINTS DUP(?)
    wpY         BYTE MAX_WAYPOINTS DUP(?)
    lastSeen    DWORD ?         ; tile index of the player's last known spot
    pathLen     DWORD ?
    pathPos     DWORD ?
    repath      DWORD ?         ; frames until the chase path is recomputed
    anim        DWORD ?
    snapTile    DWORD ?         ; tile+1 to centre on before following, 0 = none
    path        WORD MAX_PATH DUP(?)   ; tile indices produced by BFS
GUARD ENDS

CAMERA STRUCT
    tx          DWORD ?
    ty          DWORD ?
    baseAngle   SDWORD ?
    angle       SDWORD ?
    sweepDir    SDWORD ?
    meter       DWORD ?         ; how long it has seen the player
    flash       DWORD ?
CAMERA ENDS

PARTICLE STRUCT
    x           SDWORD ?        ; fixed point 24.8
    y           SDWORD ?
    vx          SDWORD ?
    vy          SDWORD ?
    life        DWORD ?
    color       DWORD ?
PARTICLE ENDS

RING STRUCT
    x           SDWORD ?
    y           SDWORD ?
    r           DWORD ?
    maxR        DWORD ?
    color       DWORD ?
RING ENDS

HISCORE STRUCT
    pname       BYTE NAME_LEN DUP(?)
    score       DWORD ?
    level       DWORD ?
    stars       DWORD ?
HISCORE ENDS

INCLUDE macros.inc

;==============================================================================
; PROTOTYPES of every module (INVOKE needs these)
;==============================================================================
; ---- engine.asm --------------------------------------------------------------
Engine_Init         PROTO
Engine_Shutdown     PROTO
Engine_PollInput    PROTO
Engine_BeginFrame   PROTO :DWORD
Engine_EndFrame     PROTO
Engine_Screenshot   PROTO :PTR BYTE
SetDrawColor        PROTO :DWORD
FillRect            PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD, :DWORD
DrawRect            PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD, :DWORD
DrawLine            PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD, :DWORD
DrawSprite          PROTO :DWORD, :SDWORD, :SDWORD, :DWORD
DrawSpriteEx        PROTO :DWORD, :SDWORD, :SDWORD, :DWORD, :DWORD, :DWORD
DrawSpriteRot       PROTO :DWORD, :SDWORD, :SDWORD, :SDWORD
KeyHeld             PROTO :DWORD
KeyHit              PROTO :DWORD
AnyKeyHit           PROTO
; ---- font.asm ----------------------------------------------------------------
Font_Build          PROTO
DrawText            PROTO :PTR BYTE, :SDWORD, :SDWORD, :DWORD, :DWORD
DrawTextLen         PROTO :PTR BYTE, :DWORD, :SDWORD, :SDWORD, :DWORD, :DWORD
DrawTextC           PROTO :PTR BYTE, :SDWORD, :DWORD, :DWORD
TextWidth           PROTO :PTR BYTE, :DWORD
; ---- sprites.asm -------------------------------------------------------------
Sprites_Build       PROTO
; ---- rng.asm (random numbers + math + string helpers) ------------------------
Rng_Seed            PROTO :DWORD
Rng_Next            PROTO
Rng_Range           PROTO :DWORD
Math_Init           PROTO
Math_Dist           PROTO :SDWORD, :SDWORD
Math_Angle          PROTO :SDWORD, :SDWORD
Math_AngleDiff      PROTO :SDWORD, :SDWORD
IntToStr            PROTO :SDWORD, :PTR BYTE
TimeToStr           PROTO :DWORD, :PTR BYTE
StrCopy             PROTO :PTR BYTE, :PTR BYTE
StrCat              PROTO :PTR BYTE, :PTR BYTE
; ---- level.asm ---------------------------------------------------------------
Level_Load          PROTO :DWORD
Level_LoadFile      PROTO :PTR BYTE
Level_Clear         PROTO
Level_TileAt        PROTO :SDWORD, :SDWORD
Level_SetTile       PROTO :SDWORD, :SDWORD, :DWORD
Level_IsSolid       PROTO :SDWORD, :SDWORD
Level_IsOpaque      PROTO :SDWORD, :SDWORD
Level_IsSolidPx     PROTO :SDWORD, :SDWORD
Level_IsOpaquePx    PROTO :SDWORD, :SDWORD
Level_Validate      PROTO
Level_Draw          PROTO
Level_LaserRot      PROTO :SDWORD, :SDWORD
Level_CountLoot     PROTO
; ---- procgen.asm -------------------------------------------------------------
Procgen_Generate    PROTO :DWORD
; ---- world.asm ---------------------------------------------------------------
World_Reset         PROTO
World_Update        PROTO
World_DrawItems     PROTO
World_DrawLasers    PROTO
World_DrawEffects   PROTO
World_Toast         PROTO :PTR BYTE, :DWORD
World_Particles     PROTO :SDWORD, :SDWORD, :DWORD, :DWORD
World_AddRing       PROTO :SDWORD, :SDWORD, :DWORD, :DWORD
World_TriggerAlarm  PROTO :DWORD
World_ThrowCan      PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD
World_OpenVault     PROTO
; ---- light.asm ---------------------------------------------------------------
Light_Init          PROTO
Light_Draw          PROTO
; ---- player.asm --------------------------------------------------------------
Player_Reset        PROTO :DWORD, :DWORD
Player_Update       PROTO
Player_Draw         PROTO
; ---- guards.asm --------------------------------------------------------------
Guards_Reset        PROTO
Guards_Add          PROTO :DWORD, :DWORD
Guards_AddWaypoint  PROTO :DWORD, :DWORD, :DWORD
Cameras_Add         PROTO :DWORD, :DWORD, :DWORD
Guards_Update       PROTO
Guards_Draw         PROTO
Guards_DrawCones    PROTO
Guards_Alert        PROTO :DWORD
Guards_HearNoise    PROTO :DWORD
Vision_LOS          PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD
; ---- pathfind.asm ------------------------------------------------------------
BFS_FindPath        PROTO :DWORD, :DWORD, :PTR WORD, :DWORD
Noise_Emit          PROTO :DWORD, :DWORD, :DWORD
; ---- hack.asm ----------------------------------------------------------------
Hack_Start          PROTO :DWORD
Hack_Update         PROTO
Hack_Draw           PROTO
; ---- scores.asm --------------------------------------------------------------
Scores_Load         PROTO
Scores_Save         PROTO
QuickSort           PROTO :SDWORD, :SDWORD
Scores_Rank         PROTO :DWORD
Scores_Insert       PROTO :PTR BYTE, :DWORD, :DWORD, :DWORD
Progress_Load       PROTO
Progress_Save       PROTO :DWORD
; ---- audio.asm ---------------------------------------------------------------
Audio_Init          PROTO
Audio_Shutdown      PROTO
Audio_Play          PROTO :DWORD
Audio_Alarm         PROTO :DWORD
Audio_Music         PROTO :DWORD
Audio_ToggleMute    PROTO
; ---- game.asm ----------------------------------------------------------------
Game_Run            PROTO
Game_StartLevel     PROTO :DWORD
Game_SetState       PROTO :DWORD
Game_FinishLevel    PROTO
Game_DrawScene      PROTO
; ---- ui.asm ------------------------------------------------------------------
UI_Title            PROTO
UI_Menu             PROTO
UI_LevelSelect      PROTO
UI_Brief            PROTO
UI_Pause            PROTO
UI_Busted           PROTO
UI_Complete         PROTO
UI_NameEntry        PROTO
UI_Scores           PROTO
UI_Help             PROTO
UI_DrawHUD          PROTO
UI_DrawPanel        PROTO :SDWORD, :SDWORD, :SDWORD, :SDWORD
; ---- launcher.asm / devconsole.asm -------------------------------------------
Launcher_Run        PROTO
Dev_Init            PROTO
Dev_Update          PROTO
Dev_Log             PROTO :PTR BYTE
; ---- Win32 functions that Irvine32's SmallWin.inc does not declare ------------
GetAsyncKeyState    PROTO :DWORD
GetEnvironmentVariableA PROTO :PTR BYTE, :PTR BYTE, :DWORD
CreateDirectoryA    PROTO :PTR BYTE, :DWORD

;==============================================================================
; Shared global variables (EXTERNDEF = PUBLIC in the module that defines the
; variable, EXTERN everywhere else)
;==============================================================================
; engine
EXTERNDEF hWindow:DWORD, hRenderer:DWORD, texAtlas:DWORD, texFont:DWORD
EXTERNDEF keyState:DWORD, keyPressed:BYTE, lastChar:DWORD
EXTERNDEF frameCount:DWORD, fpsValue:DWORD, viewOX:SDWORD, viewOY:SDWORD
; math
EXTERNDEF sinTab:REAL4, cosTab:REAL4
; level
EXTERNDEF levelMap:BYTE, itemMap:BYTE, tileFlags:BYTE
EXTERNDEF levelName:BYTE, levelBrief:BYTE, briefLines:DWORD
EXTERNDEF parSeconds:DWORD, startTX:DWORD, startTY:DWORD
EXTERNDEF laserOnT:DWORD, laserOffT:DWORD, hackRows:DWORD, ambientDark:DWORD
EXTERNDEF currentLevel:DWORD, lootInLevel:DWORD, levelError:BYTE
; world
EXTERNDEF alarmTimer:DWORD, alarmCount:DWORD, laserActive:DWORD, shakeTimer:DWORD
; player
EXTERNDEF plX:SDWORD, plY:SDWORD, plHidden:DWORD, plKeys:DWORD, plLoot:DWORD
EXTERNDEF plDiamond:DWORD, plCans:DWORD, plFlip:DWORD, plMoving:DWORD, plSneak:DWORD
EXTERNDEF plTile:DWORD, plFacing:DWORD
; guards
EXTERNDEF guards:GUARD, guardCount:DWORD, cameras:CAMERA, cameraCount:DWORD
EXTERNDEF alertMeter:DWORD, timesSpotted:DWORD
; pathfind
EXTERNDEF noiseMap:BYTE, bfsCalls:DWORD
; scores
EXTERNDEF hiScores:HISCORE, hiCount:DWORD, unlockedLevels:DWORD
; game
EXTERNDEF gameState:DWORD, prevState:DWORD, stateTimer:DWORD
EXTERNDEF levelFrames:DWORD, finalScore:DWORD, finalStars:DWORD, debugOverlay:DWORD
EXTERNDEF playerName:BYTE, menuIndex:DWORD, quitGame:DWORD
