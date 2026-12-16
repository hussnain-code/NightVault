;==============================================================================
; scores.asm  -  high-score table and saved progress (Win32 file I/O)
; Repo : https://github.com/YOUR-GITHUB-USERNAME/NightVault
;
;  * data\highscores.dat : "NVHS", count, count x HISCORE, checksum
;  * data\progress.dat   : unlocked level count + checksum
;  * QuickSort  - recursive divide-and-conquer sort (descending by score),
;                 records are swapped DWORD by DWORD with XCHG
;  * Scores_Rank - binary search for the position of a new score
;  * checksums use ROL / RCL / XOR so a hand-edited file is rejected
;==============================================================================
INCLUDE nightvault.inc

PUBLIC Scores_Load, Scores_Save, QuickSort, Scores_Rank, Scores_Insert
PUBLIC Progress_Load, Progress_Save

MAGIC       EQU 5348564Eh               ; "NVHS" in little endian

.data
hiScores    HISCORE MAX_SCORES DUP(<>)  ; array of structures
hiCount     DWORD 0
unlockedLevels DWORD 1

dataDir     BYTE "data",0
scoreFile   BYTE "data\highscores.dat",0
progFile    BYTE "data\progress.dat",0

hFile       DWORD 0
ioCount     DWORD 0
header      DWORD 2 DUP(0)              ; magic, count
fileSum     DWORD 0
progBuf     DWORD 2 DUP(0)              ; unlocked, checksum

.code
;------------------------------------------------------------------------------
; Checksum ptr, len -> EAX   (XOR each byte in, then ROL 7)
;------------------------------------------------------------------------------
Checksum PROC USES esi ptrData:PTR BYTE, len:DWORD
    mov  esi, ptrData
    mov  ecx, len
    mov  eax, 0C0A1324h                     ; seed
    jecxz done
sumLoop:
    movzx edx, BYTE PTR [esi]
    xor  eax, edx
    rol  eax, 7
    inc  esi
    loop sumLoop
done:
    ret
Checksum ENDP

;------------------------------------------------------------------------------
; Scores_Load : read the table (bad or missing file -> empty table)
;------------------------------------------------------------------------------
Scores_Load PROC
    mov  hiCount, 0
    INVOKE CreateFile, ADDR scoreFile, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING,\
                       FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    je   done
    mov  hFile, eax
    INVOKE ReadFile, hFile, ADDR header, 8, ADDR ioCount, 0
    cmp  header[0], MAGIC
    jne  bad
    mov  eax, header[4]
    cmp  eax, MAX_SCORES
    ja   bad
    imul eax, SIZEOF HISCORE
    mov  ecx, eax
    INVOKE ReadFile, hFile, ADDR hiScores, ecx, ADDR ioCount, 0
    INVOKE ReadFile, hFile, ADDR fileSum, 4, ADDR ioCount, 0
    mov  eax, header[4]
    imul eax, SIZEOF HISCORE
    INVOKE Checksum, ADDR hiScores, eax
    cmp  eax, fileSum
    jne  bad
    mov  eax, header[4]
    mov  hiCount, eax
bad:
    INVOKE CloseHandle, hFile
done:
    ret
Scores_Load ENDP

;------------------------------------------------------------------------------
Scores_Save PROC
    INVOKE CreateDirectoryA, ADDR dataDir, 0
    INVOKE CreateFile, ADDR scoreFile, GENERIC_WRITE, 0, 0, CREATE_ALWAYS,\
                       FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    je   done
    mov  hFile, eax
    mov  header[0], MAGIC
    mov  eax, hiCount
    mov  header[4], eax
    INVOKE WriteFile, hFile, ADDR header, 8, ADDR ioCount, 0
    mov  eax, hiCount
    imul eax, SIZEOF HISCORE
    push eax
    INVOKE WriteFile, hFile, ADDR hiScores, eax, ADDR ioCount, 0
    pop  eax
    INVOKE Checksum, ADDR hiScores, eax
    mov  fileSum, eax
    INVOKE WriteFile, hFile, ADDR fileSum, 4, ADDR ioCount, 0
    INVOKE CloseHandle, hFile
done:
    ret
Scores_Save ENDP

;------------------------------------------------------------------------------
; SwapRecords : ESI, EDI = two HISCORE records.  6 DWORDs swapped with XCHG.
;------------------------------------------------------------------------------
SwapRecords PROC
    mov  ecx, SIZEOF HISCORE / 4
swapLoop:
    mov  eax, [esi]
    xchg eax, [edi]                         ; XCHG with memory
    mov  [esi], eax
    add  esi, 4
    add  edi, 4
    loop swapLoop
    sub  esi, SIZEOF HISCORE
    sub  edi, SIZEOF HISCORE
    ret
SwapRecords ENDP

;------------------------------------------------------------------------------
; QuickSort lo, hi : sort hiScores[lo..hi] by score, highest first.
;   Lomuto partition, pivot = last element, then recurse on both halves.
;------------------------------------------------------------------------------
QuickSort PROC USES ebx esi edi, lo:SDWORD, hi:SDWORD
    LOCAL pivot:DWORD, i:SDWORD
    mov  eax, lo
    cmp  eax, hi
    jge  done                               ; 0 or 1 element: sorted

    ; pivot = hiScores[hi].score
    mov  eax, hi
    imul eax, SIZEOF HISCORE
    mov  eax, hiScores[eax].score
    mov  pivot, eax

    mov  eax, lo
    mov  i, eax                             ; i = next slot for a "big" element
    mov  ebx, lo                            ; j
partLoop:
    cmp  ebx, hi
    jge  partDone
    mov  eax, ebx
    imul eax, SIZEOF HISCORE
    mov  ecx, hiScores[eax].score
    cmp  ecx, pivot
    jbe  noSwap                             ; descending: bigger ones go left
    lea  edi, hiScores[eax]
    mov  eax, i
    imul eax, SIZEOF HISCORE
    lea  esi, hiScores[eax]
    call SwapRecords
    inc  i
noSwap:
    inc  ebx
    jmp  partLoop
partDone:
    ; put the pivot in its final place
    mov  eax, i
    imul eax, SIZEOF HISCORE
    lea  esi, hiScores[eax]
    mov  eax, hi
    imul eax, SIZEOF HISCORE
    lea  edi, hiScores[eax]
    call SwapRecords

    ; recurse: left part and right part
    mov  eax, i
    dec  eax
    INVOKE QuickSort, lo, eax
    mov  eax, i
    inc  eax
    INVOKE QuickSort, eax, hi
done:
    ret
QuickSort ENDP

;------------------------------------------------------------------------------
; Scores_Rank score -> EAX = 0..9 position it would get, 10 = not in the table
;   Binary search on the sorted (descending) table.
;------------------------------------------------------------------------------
Scores_Rank PROC USES ebx esi score:DWORD
    xor  esi, esi                           ; lo
    mov  ebx, hiCount                       ; hi
search:
    cmp  esi, ebx
    jge  found
    lea  eax, [esi + ebx]
    shr  eax, 1                             ; mid = (lo + hi) / 2
    mov  ecx, eax
    imul ecx, SIZEOF HISCORE
    mov  edx, hiScores[ecx].score
    cmp  edx, score
    jb   goLeft
    lea  esi, [eax + 1]                     ; table[mid] >= score -> right half
    jmp  search
goLeft:
    mov  ebx, eax                           ; left half
    jmp  search
found:
    mov  eax, esi
    cmp  eax, MAX_SCORES
    jbe  @F
    mov  eax, MAX_SCORES
@@: ret
Scores_Rank ENDP

;------------------------------------------------------------------------------
; Scores_Insert name, score, level, stars -> EAX = rank (10 = not added)
;------------------------------------------------------------------------------
Scores_Insert PROC USES ebx esi edi pName:PTR BYTE, score:DWORD, level:DWORD, stars:DWORD
    INVOKE Scores_Rank, score
    cmp  eax, MAX_SCORES
    jae  done
    mov  ebx, eax                           ; remember the rank
    ; slot = end of table, or the last entry when the table is full
    mov  eax, hiCount
    cmp  eax, MAX_SCORES
    jb   @F
    dec  eax
    jmp  haveSlot
@@: inc  hiCount
haveSlot:
    imul eax, SIZEOF HISCORE
    lea  edi, hiScores[eax]
    ASSUME edi:PTR HISCORE
    mov  eax, score
    mov  [edi].score, eax
    mov  eax, level
    mov  [edi].level, eax
    mov  eax, stars
    mov  [edi].stars, eax
    ; copy at most NAME_LEN-1 characters of the name (LODSB / STOSB)
    mov  esi, pName
    mov  ecx, NAME_LEN - 1
    cld
nameLoop:
    lodsb
    test al, al
    jz   nameEnd
    stosb
    loop nameLoop
nameEnd:
    xor  al, al
    stosb
    ASSUME edi:NOTHING
    ; sort the table again
    mov  eax, hiCount
    dec  eax
    INVOKE QuickSort, 0, eax
    INVOKE Scores_Save
    mov  eax, ebx
done:
    ret
Scores_Insert ENDP

;------------------------------------------------------------------------------
; Progress checksum: value ROL 13, then RCL through carry, XOR a constant
;------------------------------------------------------------------------------
ProgressSum PROC value:DWORD
    mov  eax, value
    rol  eax, 13
    stc                                     ; carry = 1
    rcl  eax, 3                             ; rotate through the carry flag
    xor  eax, 5A5AA5A5h
    clc                                     ; carry = 0
    rcr  eax, 7                             ; and back the other way (RCR)
    xor  eax, value
    ret
ProgressSum ENDP

; Progress_Load -> EAX = number of unlocked levels (1..NUM_LEVELS)
Progress_Load PROC
    mov  unlockedLevels, 1
    INVOKE CreateFile, ADDR progFile, GENERIC_READ, FILE_SHARE_READ, 0, OPEN_EXISTING,\
                       FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    je   done
    mov  hFile, eax
    INVOKE ReadFile, hFile, ADDR progBuf, 8, ADDR ioCount, 0
    INVOKE CloseHandle, hFile
    INVOKE ProgressSum, progBuf[0]
    cmp  eax, progBuf[4]
    jne  done                               ; tampered -> start again
    mov  eax, progBuf[0]
    mClamp eax, 1, NUM_LEVELS
    mov  unlockedLevels, eax
done:
    mov  eax, unlockedLevels
    ret
Progress_Load ENDP

Progress_Save PROC n:DWORD
    mov  eax, n
    mClamp eax, 1, NUM_LEVELS
    mov  unlockedLevels, eax
    mov  progBuf[0], eax
    INVOKE ProgressSum, eax
    mov  progBuf[4], eax
    INVOKE CreateDirectoryA, ADDR dataDir, 0
    INVOKE CreateFile, ADDR progFile, GENERIC_WRITE, 0, 0, CREATE_ALWAYS,\
                       FILE_ATTRIBUTE_NORMAL, 0
    cmp  eax, INVALID_HANDLE_VALUE
    je   done
    mov  hFile, eax
    INVOKE WriteFile, hFile, ADDR progBuf, 8, ADDR ioCount, 0
    INVOKE CloseHandle, hFile
done:
    ret
Progress_Save ENDP

END
