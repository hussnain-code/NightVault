;==============================================================================
; sprites.asm  -  NIGHT VAULT pixel art
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; All game graphics are drawn by us, right here, as 2-D arrays of characters:
; every sprite is 16 rows x 16 columns and every character is a colour from
; the palette below ('.' = transparent).  At start-up Sprites_Build converts
; them into one 256x32 texture ("atlas") with a 256-entry lookup table.
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Sprites_Build

SPR_BYTES   EQU TILE * TILE                 ; 256 characters per sprite

; one palette entry : character -> colour   (array of structures)
PALENTRY STRUCT
    chr     BYTE ?
    pad     BYTE 3 DUP(?)
    col     DWORD ?
PALENTRY ENDS

.data
palette PALENTRY <'k',,0FF0A0D1Ah>, <'d',,0FF161D3Ah>, <'n',,0FF232C50h>, <'N',,0FF323E6Eh>
        PALENTRY <'l',,0FF46558Eh>, <'g',,0FF5A6390h>, <'G',,0FF9AA4CCh>, <'w',,0FFF2F4FFh>
        PALENTRY <'c',,0FF3EF0E6h>, <'C',,0FF1F9AA8h>, <'s',,0FFE8B48Ah>, <'S',,0FFB97F5Ch>
        PALENTRY <'b',,0FF4DA3FFh>, <'B',,0FF1D4C8Ch>, <'r',,0FFFF4D5Eh>, <'R',,0FF8C1C2Ch>
        PALENTRY <'y',,0FFFFD15Ch>, <'Y',,0FFB08A2Ah>, <'o',,0FFFFB547h>, <'e',,0FF3DDC84h>
        PALENTRY <'E',,0FF1E7A48h>, <'m',,0FF7A4E2Eh>, <'M',,0FF4A2E1Ah>, <'p',,0FF9B6BFFh>
        PALENTRY <'P',,0FF4B2E8Ch>, <'f',,0FF121933h>, <'F',,0FF161E3Eh>, <'x',,0FF0B1024h>
        PALENTRY <'u',,0FF2A1E3Ah>, <'U',,0FF3A2850h>, <'v',,0FF2A2410h>, <'V',,0FF3E3418h>
        PALENTRY <'t',,0FF6B4A2Ah>, <'T',,0FF8E6538h>, <'q',,0FF2E3A66h>, <'Q',,0FF41528Ch>
        PALENTRY <'a',,0FF707A9Ah>, <'A',,0FFC0C8E0h>, <'z',,0FF2A2A3Ah>
PAL_COUNT EQU ($ - palette) / SIZEOF PALENTRY

;------------------------------------------------------------------------------
; Sprite table : SPR_COUNT sprites x 16 rows x 16 characters
;------------------------------------------------------------------------------
spriteData LABEL BYTE
; 0 SPR_FLOOR
BYTE "fffffffffffffffx","fffffffffffffffx","ffFffffffffffffx","fffffffffffffffx"
BYTE "fffffffffffffffx","fffffffffffffffx","fffffffffffFfffx","fffffffffffffffx"
BYTE "fffffffffffffffx","fffffffffffffffx","ffffffFffffffffx","fffffffffffffffx"
BYTE "fffffffffffffffx","fffffffffffffffx","fffffffffffffffx","xxxxxxxxxxxxxxxx"
; 1 SPR_FLOOR2
BYTE "FFFFFFFFFFFFFFFx","FFFFFFFFFFFFFFFx","FFFFFFFFFfFFFFFx","FFFFFFFFFFFFFFFx"
BYTE "FFFFFFFFFFFFFFFx","FFFfFFFFFFFFFFFx","FFFFFFFFFFFFFFFx","FFFFFFFFFFFFFFFx"
BYTE "FFFFFFFFFFFFFFFx","FFFFFFFFFFFFFfFx","FFFFFFFFFFFFFFFx","FFFFFFFFFFFFFFFx"
BYTE "FFFFFfFFFFFFFFFx","FFFFFFFFFFFFFFFx","FFFFFFFFFFFFFFFx","xxxxxxxxxxxxxxxx"
; 2 SPR_CARPET
BYTE "uuuuuuuUuuuuuuuu","uuuuuuUuUuuuuuuu","uuuuuUuuuUuuuuuu","uuuuUuuuuuUuuuuu"
BYTE "uuuUuuuuuuuUuuuu","uuUuuuuuuuuuUuuu","uUuuuuuuuuuuuUuu","UuuuuuuuuuuuuuUu"
BYTE "uUuuuuuuuuuuuUuu","uuUuuuuuuuuuUuuu","uuuUuuuuuuuUuuuu","uuuuUuuuuuUuuuuu"
BYTE "uuuuuUuuuUuuuuuu","uuuuuuUuUuuuuuuu","uuuuuuuUuuuuuuuu","uuuuuuuuuuuuuuuu"
; 3 SPR_VAULTFLOOR
BYTE "VVVVVVVVVVVVVVVd","VYvvvvvvvvvvvYvd","Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd"
BYTE "Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd"
BYTE "Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd"
BYTE "Vvvvvvvvvvvvvvvd","Vvvvvvvvvvvvvvvd","VYvvvvvvvvvvvYvd","dddddddddddddddd"
; 4 SPR_WALLTOP
BYTE "llllllllllllllll","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN"
BYTE "lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN"
BYTE "lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN"
BYTE "lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","lNNNNNNNNNNNNNNN","NNNNNNNNNNNNNNNN"
; 5 SPR_WALLFACE
BYTE "llllllllllllllll","NNNNNNNNNNNNNNNN","NNNNNNNNNNNNNNNN","NNNNNNNNNNNNNNNN"
BYTE "dddddddddddddddd","nnnnnnndnnnnnnnd","nnnnnnndnnnnnnnd","nnnnnnndnnnnnnnd"
BYTE "dddddddddddddddd","nnndnnnnnnndnnnn","nnndnnnnnnndnnnn","nnndnnnnnnndnnnn"
BYTE "dddddddddddddddd","nnnnnnndnnnnnnnd","nnnnnnndnnnnnnnd","kkkkkkkkkkkkkkkk"
; 6 SPR_DESK
BYTE "................",".kkkkkkkkkkkkkk.",".kTTTTTTTTTTTTk.",".kTtkkkkkttwwtk."
BYTE ".kTtkCCCktwwwtk.",".kTtkCcCkttwwtk.",".kTtkkkkktttttk.",".kTttkkkttttttk."
BYTE ".kTtttttttttttk.",".kTtttttttttttk.",".kTtttttttttttk.",".kTTTTTTTTTTTTk."
BYTE ".kkkkkkkkkkkkkk.","..kMk......kMk..","..kkk......kkk..","................"
; 7 SPR_PLANT
BYTE "................",".....e....e.....","....eEe..eEe....","...eEEEeeEEEe..."
BYTE "..eEEeEEEEeEEe..","..eEeEEeeEEeEe..","...eEEEeeEEEe...","....eEEeeEEe...."
BYTE ".....eEEEEe.....","......eEEe......",".....kkkkkk.....","....kmmmmmmk...."
BYTE "....kMmmmmMk....",".....kMmmMk.....",".....kkkkkk.....","................"
; 8 SPR_SHELF
BYTE "kkkkkkkkkkkkkkkk","kMMMMMMMMMMMMMMk","kMrrbbeeyyppbbMk","kMrrbbeeyyppbbMk"
BYTE "kMRRBBEEYYPPBBMk","kMMMMMMMMMMMMMMk","kMyyppbbrreeyyMk","kMyyppbbrreeyyMk"
BYTE "kMYYPPBBRREEYYMk","kMMMMMMMMMMMMMMk","kMeebbyyrrppbbMk","kMeebbyyrrppbbMk"
BYTE "kMEEBBYYRRPPBBMk","kMMMMMMMMMMMMMMk","kmmmmmmmmmmmmmmk","kkkkkkkkkkkkkkkk"
; 9 SPR_DOOR (locked, the 2x4 window is coloured at draw time)
BYTE "kkkkkkkkkkkkkkkk","kAAAAAAkkAAAAAAk","kAaaaaakkaaaaaAk","kAaaaaakkaaaaaAk"
BYTE "kAaaaaakkaaaaaAk","kAaaaakkkkaaaaAk","kAaaaakwwkaaaaAk","kAaaaakwwkaaaaAk"
BYTE "kAaaaakwwkaaaaAk","kAaaaakwwkaaaaAk","kAaaaakkkkaaaaAk","kAaaaaakkaaaaaAk"
BYTE "kAaaaaakkaaaaaAk","kAaaaaakkaaaaaAk","kggggggkkggggggk","kkkkkkkkkkkkkkkk"
; 10 SPR_DOOROPEN (frame only, floor shows through)
BYTE "Ak............kA","Ak............kA","Ak............kA","Ak............kA"
BYTE "Ak............kA","Ak............kA","Ak............kA","Ak............kA"
BYTE "Ak............kA","Ak............kA","Ak............kA","Ak............kA"
BYTE "Ak............kA","Ak............kA","Ak............kA","Ak............kA"
; 11 SPR_VAULTDOOR
BYTE "kkkkkkkkkkkkkkkk","kAAAAAAAAAAAAAAk","kAaaaakkkkaaaaAk","kAaakkYYYYkkaaAk"
BYTE "kAakYYyyyyYYkaAk","kAakYyykkyyYkaAk","kAkYyykAAkyyYkAk","kAkYykAwwAkyYkAk"
BYTE "kAkYykAwwAkyYkAk","kAkYyykAAkyyYkAk","kAakYyykkyyYkaAk","kAakYYyyyyYYkaAk"
BYTE "kAaakkYYYYkkaaAk","kAaaaakkkkaaaaAk","kAAAAAAAAAAAAAAk","kkkkkkkkkkkkkkkk"
; 12 SPR_EXIT
BYTE "kkkkkkkkkkkkkkkk","kEEEEEEEEEEEEEEk","kEeeeeeeeeeeeeEk","kEeeeeeweeeeeeEk"
BYTE "kEeeeeewweeeeeEk","kEeeeeewwweeeeEk","kEewwwwwwwweeeEk","kEewwwwwwwwweeEk"
BYTE "kEewwwwwwwweeeEk","kEeeeeewwweeeeEk","kEeeeeewweeeeeEk","kEeeeeeweeeeeeEk"
BYTE "kEeeeeeeeeeeeeEk","kEEEEEEEEEEEEEEk","kEEEEEEEEEEEEEEk","kkkkkkkkkkkkkkkk"
; 13 SPR_LOCKER
BYTE "kkkkkkkkkkkkkkkk","kBBBBBBBBBBBBBBk","kBbbbbbkkbbbbbBk","kBbkkkbkkbkkkbBk"
BYTE "kBbbbbbkkbbbbbBk","kBbkkkbkkbkkkbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk"
BYTE "kBbbbAbkkbAbbbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk"
BYTE "kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk","kBBBBBBBBBBBBBBk","kkkkkkkkkkkkkkkk"
; 14 SPR_TERMINAL
BYTE "................",".kkkkkkkkkkkkkk.",".kaaaaaaaaaaaak.",".kakkkkkkkkkkak."
BYTE ".kakCcCcCcCckak.",".kakcCcccCcckak.",".kakCccCccCckak.",".kakkkkkkkkkkak."
BYTE ".kaaaaaaaaaaaak.",".kkkkkkkkkkkkkk.","...kaaaaaaaak...","..kaAaAaAaAaak.."
BYTE "..kaaAaAaAaAak..","..kaaaaaaaaaak..","..kkkkkkkkkkkk..","................"
; 15 SPR_EMITTER
BYTE "................","................","................","................"
BYTE "................","................","kk............kk","kr............rk"
BYTE "kr............rk","kk............kk","................","................"
BYTE "................","................","................","................"
; 16 SPR_KEYCARD (white - tinted red / blue / yellow when drawn)
BYTE "................","................","................","...kkkkkkkkkk..."
BYTE "...kwwwwwwwwk...","...kwGGGwwwwk...","...kwGkGwwwwk...","...kwGGGwwwwk..."
BYTE "...kwwwwwwwwk...","...kGGGGGGGGk...","...kwwwwwwwwk...","...kkkkkkkkkk..."
BYTE "................","................","................","................"
; 17 SPR_CASH
BYTE "................","................","................","................"
BYTE "................","...kkkkkkkkkk...","..keeeeeeeeeek..","..keEEeeeeEEek.."
BYTE "..keeeewweeeek..","..keEEeeeeEEek..","..keeeeeeeeeek..","..kkkkkkkkkkkk.."
BYTE "..kEEEEEEEEEEk..","...kkkkkkkkkk...","................","................"
; 18 SPR_GOLD
BYTE "................","................","................","................"
BYTE "................","................","....kkkkkkkk....","...kyyyyyyyyk..."
BYTE "...kywwyyyyyk...","..kyyyyyyyyyyk..","..kYYYYYYYYYYk..","..kkkkkkkkkkkk.."
BYTE "................","................","................","................"
; 19 SPR_DIAMOND
BYTE "................","................","................",".....kkkkkk....."
BYTE "....kwcwcCck....","...kwccwccCCk...","..kkkkkkkkkkkk..","...kcwcccccCk..."
BYTE "....kcwcccCk....",".....kcwcCk.....","......kcCk......",".......kk......."
BYTE "................","................","................","................"
; 20 SPR_PLAYER0  (thief, facing right)
BYTE "................",".....kkkkk......","....kPPPPPk.....","...kPPPPPPPk...."
BYTE "...kPPsskcCk....","...kPssssccP....","...kPPsssssk....","....kkPPPPk....."
BYTE "...kPPPPPPPk....","..kPpPPPPPpPk...","..kPpPPmPPpPk...","..kspPPPPPpsk..."
BYTE "...kPPPkPPPk....","...kPPk.kPPk....","...kkkk.kkkk....","................"
; 21 SPR_PLAYER1  (walking frame)
BYTE "................",".....kkkkk......","....kPPPPPk.....","...kPPPPPPPk...."
BYTE "...kPPsskcCk....","...kPssssccP....","...kPPsssssk....","....kkPPPPk....."
BYTE "...kPPPPPPPk....","..kPpPPPPPpPk...","..kPpPPmPPpPk...","..kspPPPPPpsk..."
BYTE "...kPPPkPPPk....","..kPPk...kPPk...","..kkkk...kkkk...","................"
; 22 SPR_GUARD0  (security guard with torch, facing right)
BYTE "................",".....kkkkkk.....","....kqqqqqqk....","...kqqqqQQqqk..."
BYTE "...kkkkkkkkkkk..","....ksssskSk....","....kssssssk....",".....kkkkkk....."
BYTE "...kqqqqqqqk....","..kqQqqyqqQqk...","..kqQqqqqqQqk...","..ksQqqqqqQskoo."
BYTE "...kqqqkqqqk....","...kqqk.kqqk....","...kkkk.kkkk....","................"
; 23 SPR_GUARD1  (walking frame)
BYTE "................",".....kkkkkk.....","....kqqqqqqk....","...kqqqqQQqqk..."
BYTE "...kkkkkkkkkkk..","....ksssskSk....","....kssssssk....",".....kkkkkk....."
BYTE "...kqqqqqqqk....","..kqQqqyqqQqk...","..kqQqqqqqQqk...","..ksQqqqqqQskoo."
BYTE "...kqqqkqqqk....","..kqqk...kqqk...","..kkkk...kkkk...","................"
; 24 SPR_CAMERA (points right, rotated at draw time)
BYTE "................","................","................","................"
BYTE "...kkkkkkkk.....","..kaAAAAAAak....","..kaaaaaaaakkk..","..kaaaaaaaakrk.."
BYTE "..kaaaaaaaakkk..","..kggggggggk....","...kkkkkkkk.....",".......kk......."
BYTE ".......kk.......","................","................","................"
; 25 SPR_CAN (noise maker)
BYTE "................","................","................","................"
BYTE "......kkkk......",".....kaAAak.....",".....krrrrk.....",".....krwwrk....."
BYTE ".....krrrrk.....",".....kRRRRk.....",".....kaaaak.....","......kkkk......"
BYTE "................","................","................","................"
; 26 SPR_STAR
BYTE "................",".......kk.......","......kyyk......","......kyyk......"
BYTE ".....kyyyyk.....","kkkkkkywyykkkkkk","kyyyyyywyyyyyyyk",".kyyyyyyyyyyyyk."
BYTE "..kyyyyyyyyyyk..","...kyyyyyyyyk...","...kyyyyyyyyk...","..kyyyyYYyyyyk.."
BYTE "..kyyyYkkYyyyk..",".kyyyYk..kYyyyk.",".kyYkk....kkYyk.",".kkk........kkk."
; 27 SPR_STAR0 (empty star)
BYTE "................",".......kk.......","......kddk......","......kddk......"
BYTE ".....kddddk.....","kkkkkkddddkkkkkk","kddddddddddddddk",".kddddddddddddk."
BYTE "..kddddddddddk..","...kddddddddk...","...kddddddddk...","..kddddnnddddk.."
BYTE "..kdddnkkndddk..",".kdddnk..kndddk.",".kdnkk....kkndk.",".kkk........kkk."
; 28 SPR_LOCKERHIDE (eyes peeking out of the locker)
BYTE "kkkkkkkkkkkkkkkk","kBBBBBBBBBBBBBBk","kBbbbbbkkbbbbbBk","kBbcckbkkbkccbBk"
BYTE "kBbbbbbkkbbbbbBk","kBbkkkbkkbkkkbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk"
BYTE "kBbbbAbkkbAbbbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk"
BYTE "kBbbbbbkkbbbbbBk","kBbbbbbkkbbbbbBk","kBBBBBBBBBBBBBBk","kkkkkkkkkkkkkkkk"
SPRITE_TABLE_END LABEL BYTE

.data?
ALIGN 4
palLUT      DWORD 256 DUP(?)                ; character -> ARGB colour
atlasPix    DWORD ATLAS_W * ATLAS_H DUP(?)
iconPix     DWORD TILE * TILE DUP(?)

.code
;------------------------------------------------------------------------------
; Sprites_Build : palette LUT -> atlas pixels -> SDL texture (+ window icon)
;------------------------------------------------------------------------------
Sprites_Build PROC USES ebx esi edi
    LOCAL spr:DWORD, row:DWORD

    ; 1) palette lookup table: everything transparent, then fill the entries
    mov  edi, OFFSET palLUT
    mov  ecx, 256
    xor  eax, eax
    cld
    rep  stosd
    mov  esi, OFFSET palette
    mov  ecx, PAL_COUNT
palLoop:
    movzx eax, (PALENTRY PTR [esi]).chr
    mov  edx, (PALENTRY PTR [esi]).col
    mov  palLUT[eax*4], edx                 ; scaled index: LUT[ch] = colour
    add  esi, SIZEOF PALENTRY
    loop palLoop

    ; 2) convert every sprite into the atlas
    mov  esi, OFFSET spriteData
    mov  spr, 0
sprLoop:
    mov  row, 0
rowLoop:
    ; edi = &atlas[(sprRow*16 + row) * ATLAS_W + sprCol*16]
    mov  eax, spr
    shr  eax, 4                             ; atlas row of this sprite
    shl  eax, TILE_SHIFT
    add  eax, row
    shl  eax, 8                             ; * ATLAS_W (256)
    mov  ebx, spr
    and  ebx, 15
    shl  ebx, TILE_SHIFT
    add  eax, ebx
    lea  edi, atlasPix[eax*4]
    mov  ecx, TILE
pixLoop:
    lodsb                                   ; next palette character
    movzx eax, al
    mov  eax, palLUT[eax*4]
    stosd                                   ; store colour, EDI += 4
    loop pixLoop
    inc  row
    cmp  row, TILE
    jl   rowLoop
    inc  spr
    cmp  spr, SPR_COUNT
    jl   sprLoop

    ; 3) upload to the GPU
    INVOKE SDL_CreateTexture, hRenderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC,\
                              ATLAS_W, ATLAS_H
    mov  texAtlas, eax
    INVOKE SDL_UpdateTexture, texAtlas, 0, ADDR atlasPix, ATLAS_W * 4
    INVOKE SDL_SetTextureBlendMode, texAtlas, SDL_BLENDMODE_BLEND

    ; 4) window icon = the diamond sprite.  Copy its 16 rows with REP MOVSD.
    mov  edi, OFFSET iconPix
    mov  row, 0
iconRow:
    mov  eax, row
    add  eax, (SPR_DIAMOND SHR 4) * TILE
    shl  eax, 8
    add  eax, (SPR_DIAMOND AND 15) * TILE
    lea  esi, atlasPix[eax*4]
    mov  ecx, TILE
    rep  movsd
    inc  row
    cmp  row, TILE
    jl   iconRow
    INVOKE SDL_CreateRGBSurfaceWithFormatFrom, ADDR iconPix, TILE, TILE, 32, TILE*4,\
                                              SDL_PIXELFORMAT_ARGB8888
    test eax, eax
    jz   noIcon
    mov  ebx, eax
    INVOKE SDL_SetWindowIcon, hWindow, ebx
    INVOKE SDL_FreeSurface, ebx
noIcon:
    ret
Sprites_Build ENDP

END
