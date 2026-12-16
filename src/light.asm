;==============================================================================
; light.asm  -  darkness & lighting
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; The building is dark.  For every tile we compute how dark it is (alpha):
;   * ambient darkness of the level (DARK in the level file)
;   * the thief carries a small light: darkness fades near the player
;   * glowing things (exit, terminals, active lasers, the diamond)
;   * during an alarm the darkness turns red
; The 40x20 result is uploaded into a tiny texture and stretched over the map
; with LINEAR filtering, so the GPU blends it into smooth gradients.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Light_Init, Light_Draw

PLAYER_LIGHT    EQU 72                  ; radius of the thief's light (pixels)

.data
texLight    DWORD 0
lightRect   SDL_Rect <0, HUD_H, MAP_PX_W, MAP_PX_H>

.data?
ALIGN 4
lightPix    DWORD MAP_SIZE DUP(?)       ; one ARGB pixel per tile

.code
;------------------------------------------------------------------------------
Light_Init PROC
    INVOKE SDL_CreateTexture, hRenderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,\
                              MAP_W, MAP_H
    mov  texLight, eax
    INVOKE SDL_SetTextureBlendMode, texLight, SDL_BLENDMODE_BLEND
    INVOKE SDL_SetTextureScaleMode, texLight, SDL_ScaleModeLinear
    ret
Light_Init ENDP

;------------------------------------------------------------------------------
; Light_Draw : compute the light map and draw it over the level
;------------------------------------------------------------------------------
Light_Draw PROC USES ebx esi edi
    LOCAL tx:SDWORD, ty:SDWORD, pcx:SDWORD, pcy:SDWORD, radius:DWORD, tint:DWORD

    ; player centre and light radius (smaller inside a locker)
    mov  eax, plX
    add  eax, TILE/2
    mov  pcx, eax
    mov  eax, plY
    add  eax, TILE/2
    mov  pcy, eax
    mov  radius, PLAYER_LIGHT
    cmp  plHidden, 0
    je   @F
    mov  radius, 28
@@:
    ; colour of the darkness: deep blue, or red while the alarm is on
    mov  tint, 00030818h
    cmp  alarmTimer, 0
    je   @F
    mov  tint, 00300008h
@@:
    mov  edi, OFFSET lightPix
    xor  ebx, ebx                           ; tile index
    mov  ty, 0
rowLoop:
    mov  tx, 0
colLoop:
    mov  esi, ambientDark                   ; esi = alpha (darkness)

    ; ---- distance from the thief ----
    mov  eax, tx
    shl  eax, TILE_SHIFT
    add  eax, TILE/2
    sub  eax, pcx
    mov  ecx, ty
    shl  ecx, TILE_SHIFT
    add  ecx, TILE/2
    sub  ecx, pcy
    INVOKE Math_Dist, eax, ecx
    cmp  eax, radius
    jae  noPlayerLight
    ; alpha = ambient * dist / radius  (fades to 0 at the player)
    mul  esi
    div  radius
    mov  esi, eax
noPlayerLight:

    ; ---- glowing tiles halve the darkness ----
    movzx eax, levelMap[ebx]
    cmp  eax, T_EXIT
    je   glow
    cmp  eax, T_TERMINAL
    je   glow
    cmp  itemMap[ebx], I_DIAMOND
    je   glow
    cmp  eax, T_LASER
    jne  noGlow
    cmp  laserActive, 0
    je   noGlow
glow:
    shr  esi, 1
noGlow:
    ; pixel = alpha << 24  OR  tint
    mov  eax, esi
    shl  eax, 24
    or   eax, tint
    stosd                                   ; write pixel, EDI += 4
    inc  ebx
    inc  tx
    cmp  tx, MAP_W
    jl   colLoop
    inc  ty
    cmp  ty, MAP_H
    jl   rowLoop

    INVOKE SDL_UpdateTexture, texLight, 0, ADDR lightPix, MAP_W * 4
    mov  eax, viewOX
    mov  lightRect.x, eax
    mov  eax, viewOY
    add  eax, HUD_H
    mov  lightRect.y, eax
    INVOKE SDL_RenderCopy, hRenderer, texLight, 0, ADDR lightRect
    ret
Light_Draw ENDP

END
