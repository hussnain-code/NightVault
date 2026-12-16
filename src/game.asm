;==============================================================================
; game.asm  -  main loop, screen state machine, level start / finish, scoring
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
;   TITLE -> MENU -> (LEVEL SELECT) -> BRIEF -> PLAY <-> PAUSE / HACK
;                                              PLAY -> BUSTED  -> retry
;                                              PLAY -> COMPLETE -> NAME -> SCORES
;
; The main loop every frame:  poll input -> update the current state ->
; draw it -> present (60 FPS) -> refresh the developer console.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Game_Run, Game_StartLevel, Game_SetState, Game_FinishLevel, Game_DrawScene
PUBLIC timeBonus, stealthPct                ; used by ui.asm through EXTERN

.data
gameState   DWORD ST_TITLE
prevState   DWORD ST_TITLE
stateTimer  DWORD 0
menuIndex   DWORD 0
quitGame    DWORD 0
levelFrames DWORD 0
finalScore  DWORD 0
finalStars  DWORD 0
scoreBase   DWORD 0
timeBonus   DWORD 0
stealthPct  DWORD 100                   ; stealth multiplier in percent
stealthMul  REAL4 1.0
mulPerfect  REAL4 1.5
mulQuiet    REAL4 1.2
mulNone     REAL4 1.0
debugOverlay DWORD 0
playerName  BYTE NAME_LEN DUP(0)

envLevel    BYTE "NV_LEVEL",0
envState    BYTE "NV_STATE",0
envShot     BYTE "NV_SHOT",0
envBuf      BYTE 16 DUP(0)
autoShotAt  DWORD 0
autoName    BYTE "autoshot.bmp",0
IF DEBUG_BUILD
; ---- scripted input for automated play tests (NV_KEYS / NV_GHOST) ----
MAX_SCRIPT  EQU 200
envKeys     BYTE "NV_KEYS",0
envGhost    BYTE "NV_GHOST",0
scriptBuf   BYTE 4096 DUP(0)
scrStart    DWORD MAX_SCRIPT DUP(0)
scrCode     DWORD MAX_SCRIPT DUP(0)
scrLen      DWORD MAX_SCRIPT DUP(0)
scrCount    DWORD 0
ghostMode   DWORD 0
envTrace    BYTE "NV_TRACE",0
traceName   BYTE "trace.log",0
hTrace      DWORD 0
traceLine   BYTE 160 DUP(0)
traceDigits BYTE 16 DUP(0)
traceSp     BYTE " ",0
traceNl     BYTE 13,10,0
ENDIF
errTitle    BYTE "NIGHT VAULT",0
logStart    BYTE "Mission started: ",0
logBusted   BYTE "BUSTED - the thief was caught",0
logDone     BYTE "Mission complete!",0
lineBuf     BYTE 80 DUP(0)

.code
;------------------------------------------------------------------------------
; Game_SetState newState
;------------------------------------------------------------------------------
Game_SetState PROC s:DWORD
    mov  eax, gameState
    mov  prevState, eax
    mov  eax, s
    mov  gameState, eax
    mov  stateTimer, 0
    mov  menuIndex, 0
    ret
Game_SetState ENDP

;------------------------------------------------------------------------------
; Game_StartLevel n : 1..NUM_LEVELS or LEVEL_RANDOM -> briefing screen
;------------------------------------------------------------------------------
Game_StartLevel PROC n:DWORD
    cmp  n, LEVEL_RANDOM
    jne  fromFile
    INVOKE GetTickCount                     ; a different building every time
    INVOKE Procgen_Generate, eax
    jmp  loaded
fromFile:
    INVOKE Level_Load, n
    test eax, eax
    jnz  loaded
    INVOKE SDL_ShowSimpleMessageBox, SDL_MESSAGEBOX_ERROR, ADDR errTitle, ADDR levelError, hWindow
    INVOKE Game_SetState, ST_MENU
    ret
loaded:
    INVOKE World_Reset
    INVOKE Player_Reset, startTX, startTY
    mov  levelFrames, 0
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 0
    ENDIF
    INVOKE StrCopy, ADDR lineBuf, ADDR logStart
    INVOKE StrCat, ADDR lineBuf, ADDR levelName
    INVOKE Dev_Log, ADDR lineBuf
    INVOKE Game_SetState, ST_BRIEF
    ret
Game_StartLevel ENDP

;------------------------------------------------------------------------------
; Game_FinishLevel : the thief reached the exit with the diamond.
;   score = (loot + 5000 + time bonus) * stealth multiplier   (FPU)
;------------------------------------------------------------------------------
Game_FinishLevel PROC
    ; time bonus: 10 points for every second under par
    mov  eax, parSeconds
    imul eax, FPS
    sub  eax, levelFrames
    jg   @F
    xor  eax, eax
@@: xor  edx, edx
    mov  ecx, 6
    div  ecx                                ; frames / 6 = seconds * 10
    mov  timeBonus, eax
    mov  eax, plLoot
    add  eax, 5000
    mov  scoreBase, eax

    ; stealth multiplier and stars
    mov  finalStars, 1
    mov  stealthPct, 100
    fld  mulNone
    cmp  alarmCount, 0
    jne  rated
    inc  finalStars                         ; star 2: no alarm
    mov  stealthPct, 120
    fstp st(0)
    fld  mulQuiet
    cmp  timesSpotted, 0
    jne  rated
    mov  stealthPct, 150
    fstp st(0)
    fld  mulPerfect                         ; never spotted at all
    mov  eax, parSeconds
    imul eax, FPS
    cmp  levelFrames, eax
    ja   rated
    inc  finalStars                         ; star 3: ghost + under par
rated:
    fst  stealthMul
    fild scoreBase
    fiadd timeBonus
    fmul                                    ; ST0 = (base + bonus) * multiplier
    fistp finalScore

    ; unlock the next level
    mov  eax, currentLevel
    cmp  eax, NUM_LEVELS
    jae  noUnlock
    inc  eax
    cmp  eax, unlockedLevels
    jbe  noUnlock
    INVOKE Progress_Save, eax
noUnlock:
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 0
    ENDIF
    mPlay SFX_WIN
    INVOKE Dev_Log, ADDR logDone
    INVOKE Game_SetState, ST_COMPLETE
    ret
Game_FinishLevel ENDP

;------------------------------------------------------------------------------
; Busted : caught by a guard
;------------------------------------------------------------------------------
Busted PROC
    IF ENABLE_SOUND
    INVOKE Audio_Alarm, 0
    ENDIF
    mPlay SFX_BUSTED
    INVOKE Dev_Log, ADDR logBusted
    INVOKE Game_SetState, ST_BUSTED
    ret
Busted ENDP

;------------------------------------------------------------------------------
; Game_DrawScene : the level with everything on it (used by several states)
;------------------------------------------------------------------------------
Game_DrawScene PROC
    INVOKE Level_Draw
    INVOKE World_DrawItems
    INVOKE Player_Draw
    INVOKE Guards_Draw
    INVOKE Light_Draw
    INVOKE Guards_DrawCones
    INVOKE World_DrawLasers
    INVOKE World_DrawEffects
    INVOKE UI_DrawHUD
    ret
Game_DrawScene ENDP

;------------------------------------------------------------------------------
; UpdatePlay : one frame of the actual game
;------------------------------------------------------------------------------
UpdatePlay PROC
    INVOKE KeyHit, SC_ESCAPE
    mov  ecx, eax
    INVOKE KeyHit, SC_P
    or   eax, ecx
    jz   @F
    INVOKE Game_SetState, ST_PAUSE
    ret
@@: inc  levelFrames
    INVOKE Player_Update
    cmp  gameState, ST_PLAY
    jne  done                               ; finished / started hacking
    INVOKE Guards_Update
IF DEBUG_BUILD
    cmp  ghostMode, 0                       ; test runs: guards cannot catch
    je   @F
    xor  eax, eax
@@:
ENDIF
    test eax, eax
    jz   @F
    call Busted
    ret
@@: INVOKE World_Update
done:
    ret
UpdatePlay ENDP

;------------------------------------------------------------------------------
; UpdateHack : the world keeps running while you type on the terminal
;------------------------------------------------------------------------------
UpdateHack PROC
    INVOKE Hack_Update
    cmp  eax, 1
    jne  notSolved
    INVOKE World_OpenVault
    INVOKE Game_SetState, ST_PLAY
    ret
notSolved:
    cmp  eax, 2
    jne  notFailed
    mToast COL_RED, "HACK FAILED - SECURITY ALERTED"
    INVOKE World_TriggerAlarm, plTile
    INVOKE Game_SetState, ST_PLAY
    ret
notFailed:
    cmp  eax, 3
    jne  running
    INVOKE Game_SetState, ST_PLAY
    ret
running:
    inc  levelFrames
    INVOKE Guards_Update
    test eax, eax
    jz   @F
    call Busted
    ret
@@: INVOKE World_Update
    ret
UpdateHack ENDP

;------------------------------------------------------------------------------
; ReadEnvNumber name -> EAX = value of an environment variable, 0 if unset
;   (used for automated testing / screenshots)
;------------------------------------------------------------------------------
ReadEnvNumber PROC USES esi pName:PTR BYTE
    mov  envBuf, 0
    INVOKE GetEnvironmentVariableA, pName, ADDR envBuf, SIZEOF envBuf
    test eax, eax
    jz   none
    mov  esi, OFFSET envBuf
    xor  eax, eax
digitLoop:
    movzx ecx, BYTE PTR [esi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   done                               ; unsigned: also catches < '0'
    imul eax, 10
    add  eax, ecx
    inc  esi
    jmp  digitLoop
none:
    xor  eax, eax
done:
    ret
ReadEnvNumber ENDP

;------------------------------------------------------------------------------
; DispatchState : update + draw the current screen
;------------------------------------------------------------------------------
DispatchState PROC
    mov  eax, gameState
    cmp  eax, ST_PLAY
    jne  notPlay
    call UpdatePlay
    INVOKE Game_DrawScene
    ret
notPlay:
    cmp  eax, ST_HACK
    jne  notHack
    call UpdateHack
    INVOKE Game_DrawScene
    cmp  gameState, ST_HACK
    jne  @F
    INVOKE Hack_Draw
@@: ret
notHack:
    cmp  eax, ST_TITLE
    jne  @F
    INVOKE UI_Title
    ret
@@: cmp  eax, ST_MENU
    jne  @F
    INVOKE UI_Menu
    ret
@@: cmp  eax, ST_LEVELSEL
    jne  @F
    INVOKE UI_LevelSelect
    ret
@@: cmp  eax, ST_BRIEF
    jne  @F
    INVOKE UI_Brief
    ret
@@: cmp  eax, ST_PAUSE
    jne  @F
    INVOKE Game_DrawScene
    INVOKE UI_Pause
    ret
@@: cmp  eax, ST_BUSTED
    jne  @F
    INVOKE Game_DrawScene
    INVOKE UI_Busted
    ret
@@: cmp  eax, ST_COMPLETE
    jne  @F
    INVOKE Game_DrawScene
    INVOKE UI_Complete
    ret
@@: cmp  eax, ST_NAME
    jne  @F
    INVOKE UI_NameEntry
    ret
@@: cmp  eax, ST_SCORES
    jne  @F
    INVOKE UI_Scores
    ret
@@: cmp  eax, ST_HELP
    jne  @F
    INVOKE UI_Help
@@: ret
DispatchState ENDP


IF DEBUG_BUILD
;------------------------------------------------------------------------------
; LoadScript : NV_KEYS = "frame:scancode:length,frame:scancode:length,..."
;   frame counts levelFrames-independent main loop frames (frameCount)
;------------------------------------------------------------------------------
ScanNum PROC                                ; ESI -> text, returns EAX
    xor  eax, eax
nextDigit:
    movzx ecx, BYTE PTR [esi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   done
    imul eax, 10
    add  eax, ecx
    inc  esi
    jmp  nextDigit
done:
    ret
ScanNum ENDP

LoadScript PROC USES ebx esi
    INVOKE GetEnvironmentVariableA, ADDR envTrace, ADDR scriptBuf, 8
    test eax, eax
    jz   @F
    mov  edx, OFFSET traceName
    call CreateOutputFile
    mov  hTrace, eax
@@:
    INVOKE GetEnvironmentVariableA, ADDR envGhost, ADDR scriptBuf, 8
    mov  ghostMode, eax
    mov  scriptBuf, 0
    INVOKE GetEnvironmentVariableA, ADDR envKeys, ADDR scriptBuf, SIZEOF scriptBuf
    mov  esi, OFFSET scriptBuf
    xor  ebx, ebx
entry:
    cmp  BYTE PTR [esi], 0
    je   done
    cmp  ebx, MAX_SCRIPT
    jae  done
    call ScanNum
    mov  scrStart[ebx*4], eax
    inc  esi                                ; ':'
    call ScanNum
    mov  scrCode[ebx*4], eax
    inc  esi                                ; ':'
    call ScanNum
    mov  scrLen[ebx*4], eax
    inc  ebx
    cmp  BYTE PTR [esi], ','
    jne  done
    inc  esi
    jmp  entry
done:
    mov  scrCount, ebx
    ret
LoadScript ENDP

; TraceNum v : append " v" to traceLine
TraceNum PROC v:SDWORD
    INVOKE StrCat, ADDR traceLine, ADDR traceSp
    INVOKE IntToStr, v, ADDR traceDigits
    INVOKE StrCat, ADDR traceLine, ADDR traceDigits
    ret
TraceNum ENDP

; Trace : every 30 frames write player + guard 0 state to trace.log
Trace PROC USES esi
    cmp  hTrace, 0
    je   done
    mov  traceLine, 0
    INVOKE TraceNum, frameCount
    INVOKE TraceNum, gameState
    INVOKE TraceNum, plX
    INVOKE TraceNum, plY
    mov  esi, OFFSET guards
    ASSUME esi:PTR GUARD
    INVOKE TraceNum, [esi].px
    INVOKE TraceNum, [esi].py
    INVOKE TraceNum, [esi].state
    INVOKE TraceNum, [esi].timer
    INVOKE TraceNum, [esi].angle
    INVOKE TraceNum, [esi].wpCount
    INVOKE TraceNum, [esi].wpIndex
    INVOKE TraceNum, [esi].pathLen
    INVOKE TraceNum, [esi].pathPos
    ASSUME esi:NOTHING
    INVOKE TraceNum, plKeys
    INVOKE TraceNum, plDiamond
    INVOKE StrCat, ADDR traceLine, ADDR traceNl
    INVOKE Str_length, ADDR traceLine
    mov  ecx, eax
    mov  eax, hTrace
    mov  edx, OFFSET traceLine
    call WriteToFile
done:
    ret
Trace ENDP

; ApplyScript : press / hold / release the scripted keys for this frame
ApplyScript PROC USES ebx esi
    xor  ebx, ebx
next:
    cmp  ebx, scrCount
    jae  done
    mov  esi, scrCode[ebx*4]
    add  esi, keyState                      ; SDL's key array
    mov  eax, frameCount
    sub  eax, scrStart[ebx*4]
    jb   skip                               ; not started yet
    cmp  eax, scrLen[ebx*4]
    jb   held
    jne  skip
    mov  BYTE PTR [esi], 0                  ; released
    jmp  skip
held:
    mov  BYTE PTR [esi], 1
    test eax, eax
    jnz  skip
    mov  eax, scrCode[ebx*4]
    mov  keyPressed[eax], 1                 ; first frame = "hit"
skip:
    inc  ebx
    jmp  next
done:
    ret
ApplyScript ENDP
ENDIF
;==============================================================================
; Game_Run : open the game window and run until the player quits
;==============================================================================
Game_Run PROC
    INVOKE Engine_Init
    test eax, eax
    jz   failed
    IF ENABLE_SOUND
    INVOKE Audio_Init
    INVOKE Audio_Music, 1
    ENDIF
    INVOKE Scores_Load
    INVOKE Progress_Load
    INVOKE Dev_Init
    mov  quitGame, 0
    mov  frameCount, 0
    INVOKE Game_SetState, ST_TITLE

    ; ---- test hooks: NV_STATE / NV_LEVEL / NV_SHOT environment variables ----
IF DEBUG_BUILD
    call LoadScript
ENDIF
    INVOKE ReadEnvNumber, ADDR envShot
    mov  autoShotAt, eax
    INVOKE ReadEnvNumber, ADDR envLevel
    test eax, eax
    jz   @F
    INVOKE Game_StartLevel, eax
    INVOKE Game_SetState, ST_PLAY
@@: INVOKE ReadEnvNumber, ADDR envState
    test eax, eax
    jz   mainLoop
    push eax
    INVOKE Game_SetState, eax
    pop  eax
    cmp  eax, ST_HACK                       ; test the hacking screen directly
    jne  mainLoop
    INVOKE Hack_Start, hackRows

mainLoop:
    INVOKE Engine_PollInput
    test eax, eax
    jnz  quit                               ; window closed
IF DEBUG_BUILD
    call ApplyScript
    mov  eax, frameCount
    xor  edx, edx
    mov  ecx, 30
    div  ecx
    test edx, edx
    jnz  @F
    call Trace
@@:
ENDIF
    inc  stateTimer

    ; global keys
    INVOKE KeyHit, SC_M
    test eax, eax
    jz   @F
    IF ENABLE_SOUND
    INVOKE Audio_ToggleMute
    ENDIF
@@:
IF DEBUG_BUILD
    INVOKE KeyHit, SC_F3
    test eax, eax
    jz   @F
    xor  debugOverlay, 1
@@:
ENDIF

    INVOKE Engine_BeginFrame, COL_BG
    call DispatchState

    ; automatic screenshot for testing
    mov  eax, autoShotAt
    test eax, eax
    jz   noAuto
    cmp  eax, frameCount
    jne  noAutoQuit
    INVOKE Engine_Screenshot, ADDR autoName
noAutoQuit:
    mov  eax, autoShotAt
    add  eax, 2
    cmp  eax, frameCount
    jb   quit
noAuto:
    INVOKE Engine_EndFrame

    ; developer console refresh twice per second
    mov  eax, frameCount
    xor  edx, edx
    mov  ecx, 30
    div  ecx
    test edx, edx
    jnz  @F
    INVOKE Dev_Update
@@:
    cmp  gameState, ST_QUIT
    jne  mainLoop
quit:
    IF ENABLE_SOUND
    INVOKE Audio_Shutdown
    ENDIF
    INVOKE Engine_Shutdown
failed:
    ret
Game_Run ENDP

END
