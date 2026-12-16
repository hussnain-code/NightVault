;==============================================================================
; font.asm  -  NIGHT VAULT bitmap font (our own 5x7 pixel font)
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; Every glyph is a 2-D array of characters: 7 rows x 5 columns, '#' = pixel.
; Font_Build walks the table with LODSB and paints a 408x8 white texture.
; Text is coloured at draw time with SDL_SetTextureColorMod.
;   Supported: ASCII 32..95 (lower case is shown as upper case) plus
;   '{' = left arrow, '}' = right arrow, '|' = down arrow, '~' = bullet,
;   '^' = up arrow.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Font_Build, DrawText, DrawTextLen, DrawTextC, TextWidth

GLYPH_W     EQU 5
GLYPH_H     EQU 7
CELL_W      EQU 6                       ; glyph + 1 pixel spacing
LINE_H      EQU 9
NUM_GLYPHS  EQU 68
FONT_TEX_W  EQU NUM_GLYPHS * CELL_W     ; 408
FONT_TEX_H  EQU 8
GLYPH_BYTES EQU GLYPH_W * GLYPH_H       ; 35 bytes per glyph

.data
; ---- glyph table : 68 glyphs x 35 bytes (2-D array [glyph][row*5+col]) -------
fontData LABEL BYTE
BYTE ".....",".....",".....",".....",".....",".....","....."   ; space
BYTE "..#..","..#..","..#..","..#..","..#..",".....","..#.."   ; !
BYTE ".#.#.",".#.#.",".....",".....",".....",".....","....."   ; "
BYTE ".#.#.",".#.#.","#####",".#.#.","#####",".#.#.",".#.#."   ; #
BYTE "..#..",".####","#.#..",".###.","..#.#","####.","..#.."   ; $
BYTE "##...","##..#","...#.","..#..",".#...","#..##","...##"   ; %
BYTE ".##..","#..#.","#.#..",".#...","#.#.#","#..#.",".##.#"   ; &
BYTE "..#..","..#..",".....",".....",".....",".....","....."   ; '
BYTE "...#.","..#..",".#...",".#...",".#...","..#..","...#."   ; (
BYTE ".#...","..#..","...#.","...#.","...#.","..#..",".#..."   ; )
BYTE ".....","..#..","#.#.#",".###.","#.#.#","..#..","....."   ; *
BYTE ".....","..#..","..#..","#####","..#..","..#..","....."   ; +
BYTE ".....",".....",".....",".....",".##..","..#..",".#..."   ; ,
BYTE ".....",".....",".....","#####",".....",".....","....."   ; -
BYTE ".....",".....",".....",".....",".....",".##..",".##.."   ; .
BYTE "....#","....#","...#.","..#..",".#...","#....","#...."   ; /
BYTE ".###.","#...#","#..##","#.#.#","##..#","#...#",".###."   ; 0
BYTE "..#..",".##..","..#..","..#..","..#..","..#..",".###."   ; 1
BYTE ".###.","#...#","....#","...#.","..#..",".#...","#####"   ; 2
BYTE "####.","....#","....#",".###.","....#","....#","####."   ; 3
BYTE "...#.","..##.",".#.#.","#..#.","#####","...#.","...#."   ; 4
BYTE "#####","#....","####.","....#","....#","#...#",".###."   ; 5
BYTE "..##.",".#...","#....","####.","#...#","#...#",".###."   ; 6
BYTE "#####","....#","...#.","..#..",".#...",".#...",".#..."   ; 7
BYTE ".###.","#...#","#...#",".###.","#...#","#...#",".###."   ; 8
BYTE ".###.","#...#","#...#",".####","....#","...#.",".##.."   ; 9
BYTE ".....",".##..",".##..",".....",".##..",".##..","....."   ; :
BYTE ".....",".##..",".##..",".....",".##..","..#..",".#..."   ; ;
BYTE "...#.","..#..",".#...","#....",".#...","..#..","...#."   ; <
BYTE ".....",".....","#####",".....","#####",".....","....."   ; =
BYTE ".#...","..#..","...#.","....#","...#.","..#..",".#..."   ; >
BYTE ".###.","#...#","....#","...#.","..#..",".....","..#.."   ; ?
BYTE ".###.","#...#","#.###","#.#.#","#.###","#....",".###."   ; @
BYTE ".###.","#...#","#...#","#####","#...#","#...#","#...#"   ; A
BYTE "####.","#...#","#...#","####.","#...#","#...#","####."   ; B
BYTE ".###.","#...#","#....","#....","#....","#...#",".###."   ; C
BYTE "####.","#...#","#...#","#...#","#...#","#...#","####."   ; D
BYTE "#####","#....","#....","####.","#....","#....","#####"   ; E
BYTE "#####","#....","#....","####.","#....","#....","#...."   ; F
BYTE ".###.","#...#","#....","#.###","#...#","#...#",".####"   ; G
BYTE "#...#","#...#","#...#","#####","#...#","#...#","#...#"   ; H
BYTE ".###.","..#..","..#..","..#..","..#..","..#..",".###."   ; I
BYTE "..###","...#.","...#.","...#.","...#.","#..#.",".##.."   ; J
BYTE "#...#","#..#.","#.#..","##...","#.#..","#..#.","#...#"   ; K
BYTE "#....","#....","#....","#....","#....","#....","#####"   ; L
BYTE "#...#","##.##","#.#.#","#.#.#","#...#","#...#","#...#"   ; M
BYTE "#...#","#...#","##..#","#.#.#","#..##","#...#","#...#"   ; N
BYTE ".###.","#...#","#...#","#...#","#...#","#...#",".###."   ; O
BYTE "####.","#...#","#...#","####.","#....","#....","#...."   ; P
BYTE ".###.","#...#","#...#","#...#","#.#.#","#..#.",".##.#"   ; Q
BYTE "####.","#...#","#...#","####.","#.#..","#..#.","#...#"   ; R
BYTE ".####","#....","#....",".###.","....#","....#","####."   ; S
BYTE "#####","..#..","..#..","..#..","..#..","..#..","..#.."   ; T
BYTE "#...#","#...#","#...#","#...#","#...#","#...#",".###."   ; U
BYTE "#...#","#...#","#...#","#...#","#...#",".#.#.","..#.."   ; V
BYTE "#...#","#...#","#...#","#.#.#","#.#.#","#.#.#",".#.#."   ; W
BYTE "#...#","#...#",".#.#.","..#..",".#.#.","#...#","#...#"   ; X
BYTE "#...#","#...#",".#.#.","..#..","..#..","..#..","..#.."   ; Y
BYTE "#####","....#","...#.","..#..",".#...","#....","#####"   ; Z
BYTE ".###.",".#...",".#...",".#...",".#...",".#...",".###."   ; [
BYTE "#....","#....",".#...","..#..","...#.","....#","....#"   ; \
BYTE ".###.","...#.","...#.","...#.","...#.","...#.",".###."   ; ]
BYTE "..#..",".###.","#.#.#","..#..","..#..","..#..","..#.."   ; ^ up arrow
BYTE ".....",".....",".....",".....",".....",".....","#####"   ; _
BYTE ".....","..#..",".#...","#####",".#...","..#..","....."   ; { left arrow
BYTE ".....","..#..","...#.","#####","...#.","..#..","....."   ; } right arrow
BYTE "..#..","..#..","..#..","..#..","#.#.#",".###.","..#.."   ; | down arrow
BYTE ".....",".###.","#####","#####","#####",".###.","....."   ; ~ bullet

rcFSrc  SDL_Rect <>
rcFDst  SDL_Rect <>

.data?
ALIGN 4
fontPixels DWORD FONT_TEX_W * FONT_TEX_H DUP(?)

.code
;------------------------------------------------------------------------------
; Font_Build : convert the glyph table into a texture.
;------------------------------------------------------------------------------
Font_Build PROC USES ebx esi edi
    LOCAL glyph:DWORD, row:DWORD

    ; clear the pixel buffer to transparent (REP STOSD)
    mov  edi, OFFSET fontPixels
    mov  ecx, FONT_TEX_W * FONT_TEX_H
    xor  eax, eax
    cld
    rep  stosd

    mov  esi, OFFSET fontData               ; LODSB source
    mov  glyph, 0
glyphLoop:
    mov  row, 0
rowLoop:
    ; edi -> pixel (glyph*CELL_W, row)  =  base + (row*TEX_W + glyph*6)*4
    mov  eax, row
    imul eax, FONT_TEX_W
    mov  ebx, glyph
    lea  ebx, [ebx + ebx*2]                 ; glyph*3
    lea  eax, [eax + ebx*2]                 ; + glyph*6
    lea  edi, fontPixels[eax*4]             ; scaled index addressing
    mov  ecx, GLYPH_W
colLoop:
    lodsb                                   ; AL = next '#' or '.'
    cmp  al, '#'
    jne  @F
    mov  DWORD PTR [edi], 0FFFFFFFFh        ; opaque white pixel
@@: add  edi, 4
    loop colLoop
    inc  row
    cmp  row, GLYPH_H
    jl   rowLoop
    inc  glyph
    cmp  glyph, NUM_GLYPHS
    jl   glyphLoop

    INVOKE SDL_CreateTexture, hRenderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC,\
                              FONT_TEX_W, FONT_TEX_H
    mov  texFont, eax
    INVOKE SDL_UpdateTexture, texFont, 0, ADDR fontPixels, FONT_TEX_W * 4
    INVOKE SDL_SetTextureBlendMode, texFont, SDL_BLENDMODE_BLEND
    ret
Font_Build ENDP

;------------------------------------------------------------------------------
; GlyphIndex : AL = character  ->  EAX = glyph number 0..67
;------------------------------------------------------------------------------
GlyphIndex PROC
    movzx eax, al
    cmp  al, 'a'
    jb   notLower
    cmp  al, 'z'
    ja   notLower
    and  al, 0DFh                           ; clear bit 5: lower -> upper case
notLower:
    cmp  al, '{'
    jne  @F
    mov  eax, 64
    ret
@@: cmp  al, '}'
    jne  @F
    mov  eax, 65
    ret
@@: cmp  al, '|'
    jne  @F
    mov  eax, 66
    ret
@@: cmp  al, '~'
    jne  @F
    mov  eax, 67
    ret
@@: cmp  al, 32
    jb   bad
    cmp  al, 95
    ja   bad
    sub  eax, 32
    ret
bad:
    mov  eax, '?' - 32
    ret
GlyphIndex ENDP

;------------------------------------------------------------------------------
; DrawTextLen str, maxChars, x, y, scale, color
;   maxChars = -1 draws the whole string (used for the typewriter effect).
;   scale may include TXT_SHADOW. '\n' (10) starts a new line.
;------------------------------------------------------------------------------
DrawTextLen PROC USES ebx esi edi pStr:PTR BYTE, maxChars:DWORD, x:SDWORD, y:SDWORD, scale:DWORD, color:DWORD
    LOCAL curX:SDWORD, curY:SDWORD, sc:DWORD, left:DWORD

    mov  eax, scale
    and  eax, 0FFh
    mov  sc, eax

    test scale, TXT_SHADOW                  ; drop shadow first (recursive call)
    jz   noShadow
    mov  eax, x
    add  eax, sc
    mov  ebx, y
    add  ebx, sc
    INVOKE DrawTextLen, pStr, maxChars, eax, ebx, sc, 0B0000000h
noShadow:
    ; colour the white font texture
    mov  eax, color
    mov  ebx, eax
    shr  ebx, 16
    and  ebx, 0FFh
    mov  esi, eax
    shr  esi, 8
    and  esi, 0FFh
    and  eax, 0FFh
    INVOKE SDL_SetTextureColorMod, texFont, ebx, esi, eax
    mov  eax, color
    shr  eax, 24
    INVOKE SDL_SetTextureAlphaMod, texFont, eax

    mov  eax, x
    mov  curX, eax
    mov  eax, y
    mov  curY, eax
    mov  eax, maxChars
    mov  left, eax
    mov  esi, pStr
    mov  rcFSrc.y, 0
    mov  rcFSrc.w, GLYPH_W
    mov  rcFSrc.h, GLYPH_H
    mov  eax, sc
    imul eax, GLYPH_W
    mov  rcFDst.w, eax
    mov  eax, sc
    imul eax, GLYPH_H
    mov  rcFDst.h, eax

charLoop:
    cmp  left, 0
    je   done                               ; typewriter limit reached
    lodsb
    test al, al
    jz   done
    dec  left
    cmp  al, 10                             ; newline
    jne  notNL
    mov  eax, x
    mov  curX, eax
    mov  eax, sc
    imul eax, LINE_H
    add  curY, eax
    jmp  charLoop
notNL:
    cmp  al, ' '
    je   advance                            ; nothing to draw for a space
    call GlyphIndex
    lea  eax, [eax + eax*2]
    shl  eax, 1                             ; glyph * 6
    mov  rcFSrc.x, eax
    mov  eax, curX
    mov  rcFDst.x, eax
    mov  eax, curY
    mov  rcFDst.y, eax
    INVOKE SDL_RenderCopy, hRenderer, texFont, ADDR rcFSrc, ADDR rcFDst
advance:
    mov  eax, sc
    imul eax, CELL_W
    add  curX, eax
    jmp  charLoop
done:
    ret
DrawTextLen ENDP

;------------------------------------------------------------------------------
DrawText PROC pStr:PTR BYTE, x:SDWORD, y:SDWORD, scale:DWORD, color:DWORD
    INVOKE DrawTextLen, pStr, -1, x, y, scale, color
    ret
DrawText ENDP

;------------------------------------------------------------------------------
; TextWidth str, scale -> EAX = width in pixels of the first line
;------------------------------------------------------------------------------
TextWidth PROC USES esi pStr:PTR BYTE, scale:DWORD
    mov  esi, pStr
    xor  ecx, ecx
cnt:
    lodsb
    test al, al
    jz   counted
    cmp  al, 10
    je   counted
    inc  ecx
    jmp  cnt
counted:
    jecxz empty                             ; JECXZ: empty string -> width 0
    mov  eax, ecx
    imul eax, CELL_W
    dec  eax                                ; no spacing after the last glyph
    mov  ecx, scale
    and  ecx, 0FFh
    mul  ecx
    ret
empty:
    xor  eax, eax
    ret
TextWidth ENDP

;------------------------------------------------------------------------------
; DrawTextC str, y, scale, color : centred horizontally on the canvas
;------------------------------------------------------------------------------
DrawTextC PROC pStr:PTR BYTE, y:SDWORD, scale:DWORD, color:DWORD
    INVOKE TextWidth, pStr, scale
    mov  ecx, SCREEN_W
    sub  ecx, eax
    sar  ecx, 1                             ; (640 - width) / 2
    INVOKE DrawText, pStr, ecx, y, scale, color
    ret
DrawTextC ENDP

END
