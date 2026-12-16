;==============================================================================
; audio.asm  -  NIGHT VAULT sound: a tiny synthesizer written with the FPU
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
; There are no sound files.  Every effect and the background music loop are
; generated at start-up, one sample at a time, with the x87 FPU:
;     phase += 2*PI * frequency / 22050
;     sample = wave(phase) * volume * (1 - t)        (t = 0..1, a decay)
; wave = sine (FSIN), square (sign of the sine) or noise (our LCG).
; The 16-bit samples are handed to SDL_mixer with Mix_QuickLoad_RAW.
;==============================================================================
INCLUDE nightvault.inc

Mix_ReserveChannels PROTO C :DWORD

PUBLIC Audio_Init, Audio_Shutdown, Audio_Play, Audio_Alarm, Audio_Music, Audio_ToggleMute

RATE        EQU 22050
W_SINE      EQU 0
W_SQUARE    EQU 1
W_NOISE     EQU 2
POOL_SAMPLES EQU RATE * 16              ; room for 16 seconds of sound
CH_MUSIC    EQU 0
CH_ALARM    EQU 1

.data
audioOK     DWORD 0
muted       DWORD 0
twoPiRate   REAL8 0.000284951714            ; 2*PI / 22050
chunks      DWORD SFX_COUNT DUP(0)          ; Mix_Chunk* of every sound
soundStart  DWORD 0                         ; first sample of the sound being built
soundLen    DWORD 0
poolUsed    DWORD 0                         ; samples used in the pool
noiseSeed   DWORD 1234567

; background music: bass notes (Hz) in A minor, 16 half-second steps
musicNotes  DWORD 110,110,131,110, 82,82,98,82, 87,87,110,87, 82,82,104,123

.data?
ALIGN 4
pool        SWORD POOL_SAMPLES DUP(?)

.code
;------------------------------------------------------------------------------
; BeginSound ms : reserve a zeroed block of the pool for a new sound
;------------------------------------------------------------------------------
BeginSound PROC USES edi lenMs:DWORD
    mov  eax, lenMs
    imul eax, 22
    mov  soundLen, eax
    mov  ecx, poolUsed
    mov  soundStart, ecx
    add  ecx, eax
    cmp  ecx, POOL_SAMPLES
    jbe  @F
    mov  soundLen, 0                        ; pool full - silent sound
    ret
@@: mov  poolUsed, ecx
    mov  edi, soundStart
    lea  edi, pool[edi*2]
    mov  ecx, soundLen
    xor  eax, eax
    cld
    rep  stosw                              ; zero the samples (STOSW)
    ret
BeginSound ENDP

; EndSound id : turn the block into a Mix_Chunk
EndSound PROC id:DWORD
    mov  eax, soundStart
    lea  eax, pool[eax*2]
    mov  ecx, soundLen
    shl  ecx, 1                             ; bytes = samples * 2
    INVOKE Mix_QuickLoad_RAW, eax, ecx
    mov  ecx, id
    mov  chunks[ecx*4], eax
    ret
EndSound ENDP

;------------------------------------------------------------------------------
; Tone startMs, lenMs, f0, f1, vol, wave
;   Adds one tone (frequency sliding from f0 to f1, linear decay) into the
;   current sound, starting startMs after its beginning.  Saturating add.
;------------------------------------------------------------------------------
Tone PROC USES ebx esi edi startMs:DWORD, lenMs:DWORD, f0:DWORD, f1:DWORD, vol:DWORD, wave:DWORD
    LOCAL count:DWORD, i:DWORD, phase:REAL8, sample:SDWORD, rnd:SDWORD, half:DWORD

    mov  eax, lenMs
    imul eax, 22
    mov  count, eax
    mov  eax, startMs
    imul eax, 22
    mov  ebx, eax                           ; offset inside the sound
    add  eax, count
    cmp  eax, soundLen                      ; clip to the end of the sound
    jbe  @F
    mov  eax, soundLen
    sub  eax, ebx
    jle  done
    mov  count, eax
@@: cmp  count, 0
    je   done
    add  ebx, soundStart
    lea  edi, pool[ebx*2]                   ; EDI -> first sample
    mov  half, 16384
    fldz
    fstp phase
    mov  i, 0
sampleLoop:
    ; t = i / count
    fild i
    fidiv count                             ; ST0 = t
    ; f = f0 + (f1 - f0) * t
    fild f1
    fisub f0
    fmul st(0), st(1)
    fiadd f0                                ; ST0 = f, ST1 = t
    fmul twoPiRate                          ; ST0 = phase step
    fadd phase
    fst  phase                              ; ST0 = phase, ST1 = t

    cmp  wave, W_NOISE
    jne  notNoise
    fstp st(0)                              ; drop phase -> ST0 = t
    ; noise sample = (LCG >> 16 & 7FFF - 16384) / 16384
    mov  eax, noiseSeed
    imul eax, 1103515245
    add  eax, 12345
    mov  noiseSeed, eax
    shr  eax, 16
    and  eax, 7FFFh
    sub  eax, 16384
    mov  rnd, eax
    fild rnd
    fidiv half
    jmp  haveWave
notNoise:
    fsin                                    ; ST0 = sin(phase)
    cmp  wave, W_SQUARE
    jne  haveWave
    ftst                                    ; compare ST0 with 0.0
    fstsw ax
    fstp st(0)
    fld1
    sahf                                    ; FPU flags -> CPU flags
    jae  haveWave
    fchs                                    ; negative half -> -1
haveWave:
    ; envelope (1 - t), with a 3 ms fade-in to avoid clicks
    fld1
    fsub st(0), st(2)                       ; ST0 = 1 - t, ST1 = wave, ST2 = t
    fmulp st(1), st(0)                      ; ST0 = wave * (1 - t), ST1 = t
    mov  eax, i
    cmp  eax, 66
    jae  @F
    fimul i
    mov  eax, 66
    mov  rnd, eax
    fidiv rnd
@@: fimul vol
    fistp sample
    fstp st(0)                              ; pop t
    ; saturating add into the buffer (CMOVcc clamps to -32768..32767)
    movsx eax, WORD PTR [edi]
    add  eax, sample
    mov  ecx, 32767
    cmp  eax, ecx
    cmovg eax, ecx
    mov  ecx, -32768
    cmp  eax, ecx
    cmovl eax, ecx
    mov  [edi], ax
    add  edi, 2
    inc  i
    mov  eax, i
    cmp  eax, count
    jb   sampleLoop
done:
    ret
Tone ENDP

;------------------------------------------------------------------------------
; MakeSounds : design every effect
;------------------------------------------------------------------------------
MakeSounds PROC USES ebx esi
    ; footstep - soft noise tick
    INVOKE BeginSound, 45
    INVOKE Tone, 0, 45, 0, 0, 2600, W_NOISE
    INVOKE EndSound, SFX_STEP
    ; pickup - three rising notes
    INVOKE BeginSound, 220
    INVOKE Tone, 0, 70, 880, 880, 7000, W_SINE
    INVOKE Tone, 60, 70, 1175, 1175, 7000, W_SINE
    INVOKE Tone, 120, 100, 1568, 1568, 7000, W_SINE
    INVOKE EndSound, SFX_PICKUP
    ; keycard - two bright chimes
    INVOKE BeginSound, 300
    INVOKE Tone, 0, 120, 1046, 1046, 8000, W_SINE
    INVOKE Tone, 100, 200, 1568, 1568, 8000, W_SINE
    INVOKE EndSound, SFX_KEY
    ; door - low mechanical thunk
    INVOKE BeginSound, 220
    INVOKE Tone, 0, 200, 120, 60, 6000, W_SQUARE
    INVOKE Tone, 0, 60, 0, 0, 5000, W_NOISE
    INVOKE EndSound, SFX_DOOR
    ; alert "!" - two sharp beeps
    INVOKE BeginSound, 260
    INVOKE Tone, 0, 90, 660, 660, 6000, W_SQUARE
    INVOKE Tone, 110, 150, 990, 990, 6000, W_SQUARE
    INVOKE EndSound, SFX_ALERT
    ; suspicious "huh?" - rising tone
    INVOKE BeginSound, 220
    INVOKE Tone, 0, 220, 420, 760, 7000, W_SINE
    INVOKE EndSound, SFX_HUH
    ; hacking tick
    INVOKE BeginSound, 30
    INVOKE Tone, 0, 30, 1500, 1400, 3000, W_SQUARE
    INVOKE EndSound, SFX_TICK
    ; access granted - arpeggio
    INVOKE BeginSound, 520
    INVOKE Tone, 0, 120, 523, 523, 7000, W_SINE
    INVOKE Tone, 100, 120, 659, 659, 7000, W_SINE
    INVOKE Tone, 200, 120, 784, 784, 7000, W_SINE
    INVOKE Tone, 300, 220, 1046, 1046, 8000, W_SINE
    INVOKE EndSound, SFX_HACKOK
    ; fail - falling buzz
    INVOKE BeginSound, 380
    INVOKE Tone, 0, 380, 300, 110, 5000, W_SQUARE
    INVOKE EndSound, SFX_FAIL
    ; throw - whoosh
    INVOKE BeginSound, 240
    INVOKE Tone, 0, 240, 0, 0, 2200, W_NOISE
    INVOKE Tone, 0, 240, 380, 900, 2600, W_SINE
    INVOKE EndSound, SFX_THROW
    ; clatter of the can
    INVOKE BeginSound, 350
    INVOKE Tone, 0, 350, 0, 0, 8000, W_NOISE
    INVOKE Tone, 0, 120, 900, 600, 3000, W_SQUARE
    INVOKE Tone, 140, 90, 760, 520, 2400, W_SQUARE
    INVOKE EndSound, SFX_CLATTER
    ; menu move
    INVOKE BeginSound, 40
    INVOKE Tone, 0, 40, 880, 880, 2600, W_SQUARE
    INVOKE EndSound, SFX_MENU
    ; menu select
    INVOKE BeginSound, 90
    INVOKE Tone, 0, 90, 660, 990, 6000, W_SINE
    INVOKE EndSound, SFX_SELECT
    ; mission complete fanfare
    INVOKE BeginSound, 1300
    INVOKE Tone, 0, 160, 523, 523, 6000, W_SQUARE
    INVOKE Tone, 150, 160, 659, 659, 6000, W_SQUARE
    INVOKE Tone, 300, 160, 784, 784, 6000, W_SQUARE
    INVOKE Tone, 450, 160, 1046, 1046, 6000, W_SQUARE
    INVOKE Tone, 650, 650, 523, 523, 5000, W_SINE
    INVOKE Tone, 650, 650, 659, 659, 5000, W_SINE
    INVOKE Tone, 650, 650, 784, 784, 5000, W_SINE
    INVOKE EndSound, SFX_WIN
    ; busted - sad descending notes
    INVOKE BeginSound, 1050
    INVOKE Tone, 0, 300, 392, 370, 5000, W_SQUARE
    INVOKE Tone, 320, 300, 330, 311, 5000, W_SQUARE
    INVOKE Tone, 640, 410, 262, 98, 5000, W_SQUARE
    INVOKE EndSound, SFX_BUSTED
    ; alarm siren (looped while the alarm is on)
    INVOKE BeginSound, 1000
    INVOKE Tone, 0, 500, 600, 1150, 4000, W_SQUARE
    INVOKE Tone, 500, 500, 1150, 600, 4000, W_SQUARE
    INVOKE EndSound, SFX_ALARM

    ; background music: 16 bass notes + hi-hat ticks, 8 seconds, loops
    INVOKE BeginSound, 8000
    xor  esi, esi
noteLoop:
    mov  ebx, esi
    imul ebx, 500                           ; note start in ms
    mov  eax, musicNotes[esi*4]
    INVOKE Tone, ebx, 480, eax, eax, 3200, W_SINE
    mov  eax, musicNotes[esi*4]
    shl  eax, 1                             ; one octave up, quieter square
    INVOKE Tone, ebx, 200, eax, eax, 700, W_SQUARE
    INVOKE Tone, ebx, 25, 0, 0, 900, W_NOISE
    add  ebx, 250
    INVOKE Tone, ebx, 18, 0, 0, 500, W_NOISE
    inc  esi
    cmp  esi, 16
    jl   noteLoop
    INVOKE EndSound, SFX_MUSIC
    ret
MakeSounds ENDP

;==============================================================================
; Public interface
;==============================================================================
Audio_Init PROC
    INVOKE Mix_OpenAudio, RATE, AUDIO_S16LSB, 1, 1024
    test eax, eax
    jnz  noAudio                            ; 0 = success
    INVOKE Mix_AllocateChannels, 16
    INVOKE Mix_ReserveChannels, 2           ; 0 = music, 1 = alarm
    mov  poolUsed, 0
    call MakeSounds
    INVOKE Mix_Volume, CH_MUSIC, 36
    INVOKE Mix_Volume, CH_ALARM, 70
    mov  audioOK, 1
    mLog "Audio ready - 17 sounds synthesized with the FPU"
    ret
noAudio:
    mov  audioOK, 0
    mLog "No audio device - running silent"
    ret
Audio_Init ENDP

Audio_Shutdown PROC
    cmp  audioOK, 0
    je   @F
    INVOKE Mix_HaltChannel, -1
    INVOKE Mix_CloseAudio
    mov  audioOK, 0
@@: ret
Audio_Shutdown ENDP

Audio_Play PROC id:DWORD
    cmp  audioOK, 0
    je   @F
    mov  eax, id
    INVOKE Mix_PlayChannelTimed, -1, chunks[eax*4], 0, -1
@@: ret
Audio_Play ENDP

Audio_Alarm PROC on:DWORD
    cmp  audioOK, 0
    je   done
    cmp  on, 0
    je   off
    INVOKE Mix_PlayChannelTimed, CH_ALARM, chunks[SFX_ALARM*4], -1, -1
    ret
off:
    INVOKE Mix_HaltChannel, CH_ALARM
done:
    ret
Audio_Alarm ENDP

Audio_Music PROC on:DWORD
    cmp  audioOK, 0
    je   done
    cmp  on, 0
    je   off
    INVOKE Mix_Playing, CH_MUSIC
    test eax, eax
    jnz  done                               ; already playing
    INVOKE Mix_PlayChannelTimed, CH_MUSIC, chunks[SFX_MUSIC*4], -1, -1
    ret
off:
    INVOKE Mix_HaltChannel, CH_MUSIC
done:
    ret
Audio_Music ENDP

; Audio_ToggleMute : M key
Audio_ToggleMute PROC
    cmp  audioOK, 0
    je   done
    xor  muted, 1
    mov  eax, 128
    cmp  muted, 0
    je   @F
    xor  eax, eax
@@: INVOKE Mix_Volume, -1, eax
    cmp  muted, 0
    jne  done
    INVOKE Mix_Volume, CH_MUSIC, 36
    INVOKE Mix_Volume, CH_ALARM, 70
done:
    ret
Audio_ToggleMute ENDP

END
