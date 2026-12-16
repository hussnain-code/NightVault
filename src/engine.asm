;==============================================================================
; engine.asm  -  NIGHT VAULT mini game engine on top of SDL2
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Responsibilities
;   * open the window / renderer (1280x720 window, 640x360 pixel canvas)
;   * read keyboard input every frame (held keys + "pressed this frame")
;   * keep a steady 60 FPS using SDL_GetTicks + Sleep
;   * small drawing API: rectangles, lines, sprites from the atlas
;   * screenshots (F12) for the documentation
;==============================================================================
INCLUDE nightvault.inc

SDL_GetRendererOutputSize PROTO C :DWORD, :PTR SDWORD, :PTR SDWORD

PUBLIC Engine_Init, Engine_Shutdown, Engine_PollInput, Engine_BeginFrame
PUBLIC Engine_EndFrame, Engine_Screenshot, SetDrawColor, FillRect, DrawRect
PUBLIC DrawLine, DrawSprite, DrawSpriteEx, DrawSpriteRot, KeyHeld, KeyHit, AnyKeyHit

VK_F12          EQU 7Bh
SHOT_MAX_BYTES  EQU 1920*1080*4

.data
hWindow     DWORD 0
hRenderer   DWORD 0
texAtlas    DWORD 0
texFont     DWORD 0
keyState    DWORD 0                         ; pointer to SDL's key array
keyPressed  BYTE NUM_SCANCODES DUP(0)       ; 1 = went down this frame
lastChar    DWORD 0                         ; key code of the last key typed
frameCount  DWORD 0
fpsValue    DWORD 60
viewOX      SDWORD 0                        ; screen-shake offsets
viewOY      SDWORD 0

winTitle    BYTE "NIGHT VAULT  |  x86 Assembly Stealth Heist",0
hintScale   BYTE "SDL_RENDER_SCALE_QUALITY",0
hintZero    BYTE "0",0
errTitle    BYTE "NIGHT VAULT - engine error",0
shotDir     BYTE "screenshots",0
shotName    BYTE "screenshots\shot_000.bmp",0
SHOT_DIGITS EQU 17                          ; offset of the first digit above
wbMode      BYTE "wb",0

shotRequest DWORD 0
shotPtr     DWORD 0                         ; file name used by the request
shotCount   DWORD 0
f12Was      DWORD 0
quitFlag    DWORD 0

timeBase    DWORD 0                         ; frame pacing
paceFrames  DWORD 0
fpsTick     DWORD 0
fpsFrames   DWORD 0

rcSrc       SDL_Rect <>
rcDst       SDL_Rect <>

.data?
ALIGN 4
evBuf       BYTE SDL_EVENT_SIZE DUP(?)
shotPixels  BYTE SHOT_MAX_BYTES DUP(?)
shotW       SDWORD ?
shotH       SDWORD ?

.code
;------------------------------------------------------------------------------
; Engine_Init : create window, renderer, textures.  EAX = 1 ok, 0 failed
;------------------------------------------------------------------------------
Engine_Init PROC USES ebx
    INVOKE SDL_SetMainReady
    INVOKE SDL_Init, SDL_INIT_VIDEO OR SDL_INIT_EVENTS
    test eax, eax
    jnz  fail                               ; SDL returns 0 on success

    INVOKE SDL_SetHint, ADDR hintScale, ADDR hintZero   ; crisp nearest-neighbour scaling
    INVOKE SDL_CreateWindow, ADDR winTitle, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,\
                             WINDOW_W, WINDOW_H, SDL_WINDOW_SHOWN OR SDL_WINDOW_RESIZABLE
    test eax, eax
    jz   fail
    mov  hWindow, eax

    INVOKE SDL_CreateRenderer, hWindow, -1, SDL_RENDERER_ACCELERATED OR SDL_RENDERER_TARGETTEXTURE
    test eax, eax
    jnz  haveRenderer
    INVOKE SDL_CreateRenderer, hWindow, -1, 0          ; fall back to any renderer
    test eax, eax
    jz   fail
haveRenderer:
    mov  hRenderer, eax
    INVOKE SDL_RenderSetLogicalSize, hRenderer, SCREEN_W, SCREEN_H
    INVOKE SDL_SetRenderDrawBlendMode, hRenderer, SDL_BLENDMODE_BLEND
    INVOKE SDL_GetKeyboardState, 0
    mov  keyState, eax

    INVOKE Sprites_Build
    INVOKE Font_Build
    INVOKE Light_Init
    INVOKE SDL_RaiseWindow, hWindow

    INVOKE SDL_GetTicks
    mov  timeBase, eax
    mov  fpsTick, eax
    mov  paceFrames, 0
    mov  quitFlag, 0
    mov  eax, 1
    ret
fail:
    INVOKE SDL_GetError
    INVOKE SDL_ShowSimpleMessageBox, SDL_MESSAGEBOX_ERROR, ADDR errTitle, eax, 0
    xor  eax, eax
    ret
Engine_Init ENDP

;------------------------------------------------------------------------------
Engine_Shutdown PROC
    cmp  texAtlas, 0
    je   @F
    INVOKE SDL_DestroyTexture, texAtlas
    mov  texAtlas, 0
@@: cmp  texFont, 0
    je   @F
    INVOKE SDL_DestroyTexture, texFont
    mov  texFont, 0
@@: cmp  hRenderer, 0
    je   @F
    INVOKE SDL_DestroyRenderer, hRenderer
    mov  hRenderer, 0
@@: cmp  hWindow, 0
    je   @F
    INVOKE SDL_DestroyWindow, hWindow
    mov  hWindow, 0
@@: INVOKE SDL_Quit
    ret
Engine_Shutdown ENDP

;------------------------------------------------------------------------------
; Engine_PollInput : process all pending SDL events.
;   EAX = 1 when the user closed the window.
;------------------------------------------------------------------------------
Engine_PollInput PROC USES ebx edi
    ; clear "pressed this frame" flags with a string primitive
    mov  edi, OFFSET keyPressed
    mov  ecx, NUM_SCANCODES
    xor  eax, eax
    cld
    rep  stosb
    mov  lastChar, 0

pollLoop:
    INVOKE SDL_PollEvent, ADDR evBuf
    test eax, eax
    jz   pollDone
    mov  eax, DWORD PTR evBuf               ; event type
    cmp  eax, SDL_QUIT_EVENT
    jne  notQuit
    mov  quitFlag, 1
    jmp  pollLoop
notQuit:
    cmp  eax, SDL_KEYDOWN
    jne  pollLoop
    mov  ebx, DWORD PTR evBuf[KEV_SCANCODE]
    cmp  ebx, NUM_SCANCODES
    jae  pollLoop
    mov  eax, DWORD PTR evBuf[KEV_SYM]
    mov  lastChar, eax                      ; typing works with key repeat too
    cmp  BYTE PTR evBuf[KEV_REPEAT], 0
    jne  pollLoop                           ; ignore auto-repeat for "pressed"
    mov  keyPressed[ebx], 1
    jmp  pollLoop
pollDone:

    ; F12 = screenshot.  Read with the Win32 GetAsyncKeyState (non-blocking):
    ; bit 15 of the result is set while the key is down.
    INVOKE GetAsyncKeyState, VK_F12
    test ax, 8000h
    setnz bl                                ; SETcc: bl = key down ?
    movzx ebx, bl
    cmp  ebx, f12Was
    je   noShot
    mov  f12Was, ebx
    test ebx, ebx
    jz   noShot
    mov  shotRequest, 1
    mov  shotPtr, 0
noShot:
    mov  eax, quitFlag
    ret
Engine_PollInput ENDP

;------------------------------------------------------------------------------
KeyHeld PROC sc:DWORD
    mov  eax, keyState
    add  eax, sc
    movzx eax, BYTE PTR [eax]
    ret
KeyHeld ENDP

; KeyHit sc -> EAX = 1 if the key went down this frame (changes only EAX)
KeyHit PROC sc:DWORD
    mov  eax, sc
    movzx eax, keyPressed[eax]
    ret
KeyHit ENDP

; AnyKeyHit : EAX = 1 if any key went down this frame.
; REPE SCASB keeps scanning while bytes equal AL (=0) - stops at the first 1.
AnyKeyHit PROC USES edi
    mov  edi, OFFSET keyPressed
    mov  ecx, NUM_SCANCODES
    xor  eax, eax
    cld
    repe scasb
    setne al                                ; ZF=0 -> found a non-zero byte
    ret
AnyKeyHit ENDP

;------------------------------------------------------------------------------
Engine_BeginFrame PROC color:DWORD
    INVOKE SetDrawColor, color
    INVOKE SDL_RenderClear, hRenderer
    ret
Engine_BeginFrame ENDP

;------------------------------------------------------------------------------
; Engine_EndFrame : (screenshot) present, FPS counter, frame pacing.
; Frame n should start at  timeBase + n*1000/60  ms  -> MUL then DIV.
;------------------------------------------------------------------------------
Engine_EndFrame PROC USES ebx
    cmp  shotRequest, 0
    je   @F
    call CaptureFrame
@@: INVOKE SDL_RenderPresent, hRenderer
    inc  frameCount
    inc  fpsFrames

    ; ---- FPS: frames counted during the last second
    INVOKE SDL_GetTicks
    mov  ebx, eax
    sub  eax, fpsTick
    cmp  eax, 1000
    jb   pace
    mov  eax, fpsFrames
    mov  fpsValue, eax
    mov  fpsFrames, 0
    mov  fpsTick, ebx

pace:
    inc  paceFrames
    INVOKE SDL_GetTicks
    mov  ebx, eax                           ; ebx = now
    mov  eax, paceFrames
    mov  ecx, 1000
    mul  ecx                                ; EDX:EAX = frames * 1000
    mov  ecx, FPS
    div  ecx                                ; EAX = ms since timeBase
    add  eax, timeBase                      ; target time of the next frame
    sub  eax, ebx                           ; eax = ms to wait (signed)
    jle  late
    cmp  eax, 100
    ja   rebase
    INVOKE Sleep, eax                       ; Win32 Sleep - give the CPU back
    ret
late:
    neg  eax
    cmp  eax, 250                           ; far behind (window dragged...)?
    jb   done
rebase:
    mov  timeBase, ebx
    mov  paceFrames, 0
done:
    ret
Engine_EndFrame ENDP

;------------------------------------------------------------------------------
; Engine_Screenshot : request a screenshot of the next frame.
;   name = NULL -> screenshots\shot_NNN.bmp
;------------------------------------------------------------------------------
Engine_Screenshot PROC fname:PTR BYTE
    mov  eax, fname
    mov  shotPtr, eax
    mov  shotRequest, 1
    ret
Engine_Screenshot ENDP

; CaptureFrame : read back the renderer and save it as a BMP file.
CaptureFrame PROC USES ebx esi
    mov  shotRequest, 0
    INVOKE SDL_GetRendererOutputSize, hRenderer, ADDR shotW, ADDR shotH
    mov  eax, shotW
    imul eax, shotH
    shl  eax, 2                             ; * 4 bytes per pixel
    cmp  eax, SHOT_MAX_BYTES
    ja   done
    mov  eax, shotW
    shl  eax, 2                             ; pitch
    mov  ebx, eax
    INVOKE SDL_RenderReadPixels, hRenderer, 0, SDL_PIXELFORMAT_ARGB8888, ADDR shotPixels, ebx
    INVOKE SDL_CreateRGBSurfaceWithFormatFrom, ADDR shotPixels, shotW, shotH, 32, ebx,\
                                              SDL_PIXELFORMAT_ARGB8888
    test eax, eax
    jz   done
    mov  esi, eax                           ; esi = surface

    mov  eax, shotPtr
    test eax, eax
    jnz  haveName
    ; build screenshots\shot_NNN.bmp  (three decimal digits via DIV)
    INVOKE CreateDirectoryA, ADDR shotDir, 0
    mov  eax, shotCount
    inc  shotCount
    mov  ecx, 10
    xor  edx, edx
    div  ecx
    add  dl, '0'
    mov  shotName[SHOT_DIGITS+2], dl
    xor  edx, edx
    div  ecx
    add  dl, '0'
    mov  shotName[SHOT_DIGITS+1], dl
    xor  edx, edx
    div  ecx
    add  dl, '0'
    mov  shotName[SHOT_DIGITS], dl
    mov  eax, OFFSET shotName
haveName:
    INVOKE SDL_RWFromFile, eax, ADDR wbMode
    test eax, eax
    jz   freeSurf
    INVOKE SDL_SaveBMP_RW, esi, eax, 1
    mLog "Screenshot saved."
freeSurf:
    INVOKE SDL_FreeSurface, esi
done:
    ret
CaptureFrame ENDP

;------------------------------------------------------------------------------
; SetDrawColor : colour given as 0AARRGGBBh.  The COLOR32 union lets us read
; the same DWORD as four separate bytes.
;------------------------------------------------------------------------------
SetDrawColor PROC USES ebx esi edi color:DWORD
    LOCAL clr:COLOR32
    mov  eax, color
    mov  clr.argb, eax
    movzx eax, clr.red
    movzx ebx, clr.green
    movzx esi, clr.blue
    movzx edi, clr.alpha
    INVOKE SDL_SetRenderDrawColor, hRenderer, eax, ebx, esi, edi
    ret
SetDrawColor ENDP

;------------------------------------------------------------------------------
; FillRect / DrawRect : x, y, w, h in canvas pixels
;------------------------------------------------------------------------------
FillRect PROC x:SDWORD, y:SDWORD, w:SDWORD, h:SDWORD, color:DWORD
    INVOKE SetDrawColor, color
    mov  eax, x
    mov  rcDst.x, eax
    mov  eax, y
    mov  rcDst.y, eax
    mov  eax, w
    mov  rcDst.w, eax
    mov  eax, h
    mov  rcDst.h, eax
    INVOKE SDL_RenderFillRect, hRenderer, ADDR rcDst
    ret
FillRect ENDP

DrawRect PROC x:SDWORD, y:SDWORD, w:SDWORD, h:SDWORD, color:DWORD
    INVOKE SetDrawColor, color
    mov  eax, x
    mov  rcDst.x, eax
    mov  eax, y
    mov  rcDst.y, eax
    mov  eax, w
    mov  rcDst.w, eax
    mov  eax, h
    mov  rcDst.h, eax
    INVOKE SDL_RenderDrawRect, hRenderer, ADDR rcDst
    ret
DrawRect ENDP

DrawLine PROC x1:SDWORD, y1:SDWORD, x2:SDWORD, y2:SDWORD, color:DWORD
    INVOKE SetDrawColor, color
    INVOKE SDL_RenderDrawLine, hRenderer, x1, y1, x2, y2
    ret
DrawLine ENDP

;------------------------------------------------------------------------------
; SpriteSrc : fill rcSrc for sprite id.  Atlas = 16 sprites per row:
;   column = id AND 15 ,  row = id SHR 4 , pixel = (col|row) SHL 4
;------------------------------------------------------------------------------
SpriteSrc PROC id:DWORD
    mov  eax, id
    and  eax, 15
    shl  eax, TILE_SHIFT
    mov  rcSrc.x, eax
    mov  eax, id
    shr  eax, 4
    shl  eax, TILE_SHIFT
    mov  rcSrc.y, eax
    mov  rcSrc.w, TILE
    mov  rcSrc.h, TILE
    ret
SpriteSrc ENDP

;------------------------------------------------------------------------------
; DrawSprite id, x, y, flip   (flip = 1 mirrors horizontally)
;------------------------------------------------------------------------------
DrawSprite PROC id:DWORD, x:SDWORD, y:SDWORD, flip:DWORD
    INVOKE SpriteSrc, id
    mov  eax, x
    mov  rcDst.x, eax
    mov  eax, y
    mov  rcDst.y, eax
    mov  rcDst.w, TILE
    mov  rcDst.h, TILE
    cmp  flip, 0
    jne  special
    INVOKE SDL_RenderCopy, hRenderer, texAtlas, ADDR rcSrc, ADDR rcDst
    ret
special:
    ; bit 0 = mirror, bit 1 = rotate 90 degrees.
    ; 90.0 as an IEEE-754 double is 40568000_00000000h -> high DWORD only.
    mov  eax, flip
    xor  ecx, ecx
    test eax, 2
    jz   @F
    mov  ecx, 40568000h
@@: and  eax, 1
    INVOKE SDL_RenderCopyEx, hRenderer, texAtlas, ADDR rcSrc, ADDR rcDst, 0, ecx, 0, eax
    ret
DrawSprite ENDP

;------------------------------------------------------------------------------
; DrawSpriteRot id, x, y, degrees : any rotation angle.
;   The FPU converts the integer angle into the C "double" SDL expects.
;------------------------------------------------------------------------------
DrawSpriteRot PROC id:DWORD, x:SDWORD, y:SDWORD, deg:SDWORD
    LOCAL angle:REAL8
    INVOKE SpriteSrc, id
    mov  eax, x
    mov  rcDst.x, eax
    mov  eax, y
    mov  rcDst.y, eax
    mov  rcDst.w, TILE
    mov  rcDst.h, TILE
    fild deg
    fstp angle                              ; integer -> 64-bit double
    INVOKE SDL_RenderCopyEx, hRenderer, texAtlas, ADDR rcSrc, ADDR rcDst,\
                             DWORD PTR angle, DWORD PTR angle+4, 0, SDL_FLIP_NONE
    ret
DrawSpriteRot ENDP

;------------------------------------------------------------------------------
; DrawSpriteEx id, x, y, scale, tint(0AARRGGBBh), flip
;   tint multiplies the sprite colours; its alpha byte is the opacity.
;   The colour bytes are pulled out with SHR + AND (no union this time).
;------------------------------------------------------------------------------
DrawSpriteEx PROC USES ebx esi edi id:DWORD, x:SDWORD, y:SDWORD, scale:DWORD, tint:DWORD, flip:DWORD
    mov  eax, tint
    mov  ebx, eax
    shr  ebx, 16
    and  ebx, 0FFh                          ; red
    mov  esi, eax
    shr  esi, 8
    and  esi, 0FFh                          ; green
    mov  edi, eax
    and  edi, 0FFh                          ; blue
    INVOKE SDL_SetTextureColorMod, texAtlas, ebx, esi, edi
    mov  eax, tint
    shr  eax, 24                            ; alpha
    INVOKE SDL_SetTextureAlphaMod, texAtlas, eax

    INVOKE SpriteSrc, id
    mov  eax, x
    mov  rcDst.x, eax
    mov  eax, y
    mov  rcDst.y, eax
    mov  eax, scale
    shl  eax, TILE_SHIFT                    ; 16 * scale
    mov  rcDst.w, eax
    mov  rcDst.h, eax
    INVOKE SDL_RenderCopyEx, hRenderer, texAtlas, ADDR rcSrc, ADDR rcDst, 0, 0, 0, flip

    INVOKE SDL_SetTextureColorMod, texAtlas, 255, 255, 255
    INVOKE SDL_SetTextureAlphaMod, texAtlas, 255
    ret
DrawSpriteEx ENDP

END
