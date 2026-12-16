# LinkedIn post: NIGHT VAULT

Copy the text below. Attach 3–4 screenshots from `docs/screenshots/` (05_gameplay, 07_hacking, 06_alarm, 08_mission_complete), or better, a 30–60 second screen recording of one heist.

---

🕵️ **I built a stealth heist game in pure x86 assembly.**

For my Computer Organization & Assembly Language Lab (CEL324) at **Bahria University Islamabad**, I made **NIGHT VAULT**, a top-down stealth game written in 32-bit MASM with the Irvine32 library and SDL2.

You play a thief who breaks into four buildings at night. You sneak past guards and security cameras, collect keycards, hack the vault, steal the diamond, and escape without being seen.

**What's inside (all hand-written in assembly):**
🔦 **Guard AI**: vision cones with line-of-sight checks, a suspicion meter, and a state machine (patrol → suspicious → investigate → chase → search).
🧭 **BFS pathfinding** with an explicit queue, so guards chase you around walls.
👣 **Noise system**: footsteps spread through rooms with a **recursive flood fill**, and walls block the sound.
🔐 **BIT-LOCK hacking**: every row is a scrambled byte. You rotate it with real `ROL`/`ROR` instructions until `current XOR key == 0`.
🏗️ **Random Heist mode**: a new building every time, generated with **recursive backtracking**.
🏆 **Hall of Fame**: sorted with **QuickSort**, ranked with **binary search**, and saved with Win32 `CreateFile`/`WriteFile` plus a checksum built from `ROL`/`RCL`/`RCR`.
🎵 **Synthesised sound**: every effect and the music loop are generated with the **FPU** (sine, square and noise waves). There are no audio files.
💡 **Dynamic lighting**, particles, animated menus, and a pixel font that is also drawn by my own code.
🖥️ A **console launcher** that checks levels with a **DFS**, and a live **developer console** showing FPS and each guard's AI state.

**One small piece of code: keycards are just bits.**
```asm
; door: can the thief open it?
    sub  eax, T_DOOR_R             ; 0 red, 1 blue, 2 yellow
    mov  esi, eax
    bt   plKeys, esi               ; Bit Test: copies that bit into the Carry flag
    jnc  noKey                     ; no keycard -> "LOCKED"
    mov  levelMap[ebx], T_OPENDOOR
; keycard pickup:
    bts  plKeys, eax               ; Bit Test and Set: the keycard is collected
```

**Assembly concepts used:** procedures with register and stack parameters, `PROTO`/`INVOKE`, stack frames with `ENTER`/`LEAVE`, `STRUCT` arrays and a `UNION`, macros and conditional assembly, 19 modules with `PUBLIC`/`EXTERN`, string primitives (`REP MOVSB`, `REPNE SCASB`, `REPE CMPSB`), `SETcc`/`CMOVcc`, the FPU, and 2-D arrays with scaled-index addressing.

About 10,000 lines of assembly, 19 modules, 4 levels plus endless random ones.

🔗 GitHub: https://github.com/YOUR-GITHUB-USERNAME/NightVault

What surprised me most: once you write BFS with nothing but registers and a WORD array as the queue, you never forget how it works. 😄

#Assembly #x86 #MASM #GameDev #ComputerArchitecture #BahriaUniversity #LowLevelProgramming #COAL

---

Before posting:
1. Run `python tools/set_github.py <your-username>` so the link above becomes your real link.
2. Put the post link into `tools/make_docs.py` (`STUDENT["linkedin"]`) and run `python tools/make_docs.py` again, so the documentation and `links.txt` include it.
