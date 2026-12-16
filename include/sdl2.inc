;==============================================================================
; sdl2.inc  -  Hand-written MASM prototypes/constants for the parts of SDL2 and
;              SDL2_mixer that NIGHT VAULT uses.
; Project : NIGHT VAULT - a stealth heist game in x86 assembly (MASM32)
; Repo    : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; SDL is written in C and uses the C calling convention (__cdecl): the caller
; pushes arguments right-to-left and the caller cleans the stack.  Declaring a
; PROTO with the "C" language type makes INVOKE do exactly that for us.
;==============================================================================

; ---- SDL_Init flags --------------------------------------------------------
SDL_INIT_AUDIO          EQU 00000010h
SDL_INIT_VIDEO          EQU 00000020h
SDL_INIT_EVENTS         EQU 00004000h

; ---- window / renderer ------------------------------------------------------
SDL_WINDOWPOS_CENTERED  EQU 2FFF0000h
SDL_WINDOW_SHOWN        EQU 00000004h
SDL_WINDOW_RESIZABLE    EQU 00000020h
SDL_RENDERER_ACCELERATED EQU 2
SDL_RENDERER_TARGETTEXTURE EQU 8
SDL_PIXELFORMAT_ARGB8888 EQU 16362004h
SDL_TEXTUREACCESS_STATIC    EQU 0
SDL_TEXTUREACCESS_STREAMING EQU 1
SDL_BLENDMODE_NONE      EQU 0
SDL_BLENDMODE_BLEND     EQU 1
SDL_BLENDMODE_ADD       EQU 2
SDL_ScaleModeNearest    EQU 0
SDL_ScaleModeLinear     EQU 1
SDL_FLIP_NONE           EQU 0
SDL_FLIP_HORIZONTAL     EQU 1
SDL_MESSAGEBOX_ERROR    EQU 10h

; ---- events ------------------------------------------------------------------
SDL_QUIT_EVENT          EQU 100h
SDL_KEYDOWN             EQU 300h
SDL_KEYUP               EQU 301h
SDL_EVENT_SIZE          EQU 56          ; sizeof(SDL_Event)

; offsets inside an SDL_KeyboardEvent
KEV_REPEAT              EQU 13          ; Uint8 repeat
KEV_SCANCODE            EQU 16          ; keysym.scancode
KEV_SYM                 EQU 20          ; keysym.sym  (key code = ASCII for letters)

; ---- scancodes (physical keys) ---------------------------------------------
SC_A        EQU 4
SC_D        EQU 7
SC_E        EQU 8
SC_F        EQU 9
SC_M        EQU 16
SC_P        EQU 19
SC_Q        EQU 20
SC_R        EQU 21
SC_S        EQU 22
SC_W        EQU 26
SC_1        EQU 30
SC_RETURN   EQU 40
SC_ESCAPE   EQU 41
SC_BACKSPACE EQU 42
SC_TAB      EQU 43
SC_SPACE    EQU 44
SC_F1       EQU 58
SC_F3       EQU 60
SC_F9       EQU 66
SC_F12      EQU 69
SC_RIGHT    EQU 79
SC_LEFT     EQU 80
SC_DOWN     EQU 81
SC_UP       EQU 82
SC_KP_ENTER EQU 88
SC_LSHIFT   EQU 225
SC_RSHIFT   EQU 229
NUM_SCANCODES EQU 512

; ---- audio -------------------------------------------------------------------
AUDIO_S16LSB            EQU 8010h

; ---- structures (must match the C layout byte for byte) ---------------------
SDL_Rect STRUCT
    x   SDWORD ?
    y   SDWORD ?
    w   SDWORD ?
    h   SDWORD ?
SDL_Rect ENDS

SDL_Point STRUCT
    x   SDWORD ?
    y   SDWORD ?
SDL_Point ENDS

; SDL_Vertex = { SDL_FPoint position; SDL_Color color; SDL_FPoint tex_coord; }
SDL_Vertex STRUCT
    px  REAL4 ?
    py  REAL4 ?
    cr  BYTE ?
    cg  BYTE ?
    cb  BYTE ?
    ca  BYTE ?
    tu  REAL4 ?
    tv  REAL4 ?
SDL_Vertex ENDS

; ---- SDL core ----------------------------------------------------------------
SDL_SetMainReady        PROTO C
SDL_Init                PROTO C :DWORD
SDL_Quit                PROTO C
SDL_GetError            PROTO C
SDL_SetHint             PROTO C :PTR BYTE, :PTR BYTE
SDL_GetTicks            PROTO C
SDL_ShowSimpleMessageBox PROTO C :DWORD, :PTR BYTE, :PTR BYTE, :DWORD

SDL_CreateWindow        PROTO C :PTR BYTE, :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
SDL_DestroyWindow       PROTO C :DWORD
SDL_SetWindowIcon       PROTO C :DWORD, :DWORD
SDL_RaiseWindow         PROTO C :DWORD

SDL_CreateRenderer      PROTO C :DWORD, :SDWORD, :DWORD
SDL_DestroyRenderer     PROTO C :DWORD
SDL_RenderSetLogicalSize PROTO C :DWORD, :DWORD, :DWORD
SDL_SetRenderDrawColor  PROTO C :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
SDL_SetRenderDrawBlendMode PROTO C :DWORD, :DWORD
SDL_RenderClear         PROTO C :DWORD
SDL_RenderPresent       PROTO C :DWORD
SDL_RenderFillRect      PROTO C :DWORD, :PTR SDL_Rect
SDL_RenderDrawRect      PROTO C :DWORD, :PTR SDL_Rect
SDL_RenderDrawLine      PROTO C :DWORD, :SDWORD, :SDWORD, :SDWORD, :SDWORD
SDL_RenderDrawPoints    PROTO C :DWORD, :PTR SDL_Point, :DWORD
SDL_RenderCopy          PROTO C :DWORD, :DWORD, :PTR SDL_Rect, :PTR SDL_Rect
; angle is a C "double" (8 bytes) - we pass it as two DWORDs (low, high)
SDL_RenderCopyEx        PROTO C :DWORD, :DWORD, :PTR SDL_Rect, :PTR SDL_Rect, :DWORD, :DWORD, :DWORD, :DWORD
SDL_RenderGeometry      PROTO C :DWORD, :DWORD, :PTR SDL_Vertex, :DWORD, :DWORD, :DWORD
SDL_RenderReadPixels    PROTO C :DWORD, :DWORD, :DWORD, :PTR, :DWORD

SDL_CreateTexture       PROTO C :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
SDL_DestroyTexture      PROTO C :DWORD
SDL_UpdateTexture       PROTO C :DWORD, :DWORD, :PTR, :DWORD
SDL_SetTextureBlendMode PROTO C :DWORD, :DWORD
SDL_SetTextureColorMod  PROTO C :DWORD, :DWORD, :DWORD, :DWORD
SDL_SetTextureAlphaMod  PROTO C :DWORD, :DWORD
SDL_SetTextureScaleMode PROTO C :DWORD, :DWORD

SDL_CreateRGBSurfaceWithFormatFrom PROTO C :PTR, :DWORD, :DWORD, :DWORD, :DWORD, :DWORD
SDL_FreeSurface         PROTO C :DWORD
SDL_RWFromFile          PROTO C :PTR BYTE, :PTR BYTE
SDL_SaveBMP_RW          PROTO C :DWORD, :DWORD, :DWORD

SDL_PollEvent           PROTO C :PTR
SDL_GetKeyboardState    PROTO C :PTR DWORD

; ---- SDL_mixer -----------------------------------------------------------------
Mix_OpenAudio           PROTO C :DWORD, :DWORD, :DWORD, :DWORD
Mix_CloseAudio          PROTO C
Mix_AllocateChannels    PROTO C :DWORD
Mix_QuickLoad_RAW       PROTO C :PTR, :DWORD
Mix_FreeChunk           PROTO C :DWORD
Mix_PlayChannelTimed    PROTO C :SDWORD, :DWORD, :SDWORD, :SDWORD
Mix_HaltChannel         PROTO C :SDWORD
Mix_Volume              PROTO C :SDWORD, :SDWORD
Mix_Playing             PROTO C :SDWORD
