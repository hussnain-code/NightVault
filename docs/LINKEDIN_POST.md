# LinkedIn post: NIGHT VAULT

Plain text (LinkedIn does not render Markdown). Copy everything between the lines.
Attach these images from `docs/screenshots/`: 05_gameplay, 07_hacking, 06_alarm, 08_mission_complete, 13_launcher_menu.

---

🕵️ I built a stealth heist game in pure x86 assembly.

For my Computer Organization & Assembly Language Lab (CEL324) at Bahria University Islamabad, I made NIGHT VAULT, a top-down stealth game written in 32-bit MASM with the Irvine32 library and SDL2.

You play a thief who breaks into four buildings at night. You sneak past guards and security cameras, collect keycards, hack the vault, steal the diamond, and escape without being seen.

What's inside (all hand-written in assembly):
🔦 Guard AI: vision cones with line-of-sight checks, a suspicion meter and a state machine (patrol → suspicious → investigate → chase → search)
🧭 BFS pathfinding with an explicit queue, so guards chase you around walls
👣 Noise system: footsteps spread through rooms with a recursive flood fill, and walls block the sound
🔐 BIT-LOCK hacking: every row is a scrambled byte that you rotate with real ROL / ROR instructions until current XOR key = 0
🏗️ Random Heist mode: a new building every time, generated with recursive backtracking
🏆 Hall of Fame: sorted with QuickSort, ranked with binary search, saved with Win32 CreateFile / WriteFile and a ROL / RCL / RCR checksum
🎵 Synthesised sound: every effect and the music loop are generated on the FPU. No audio files.
💡 Dynamic lighting, particles, animated menus and a pixel font drawn by my own code
🖥️ A console launcher that checks every level with a DFS, and a live developer console showing FPS and each guard's AI state

One small piece of code: keycards are just bits.

  bt   plKeys, esi      ; copy the keycard's bit into the Carry flag
  jnc  noKey            ; no keycard → "LOCKED"
  ...
  bts  plKeys, eax      ; keycard picked up: set its bit

Assembly concepts used: procedures with register and stack parameters, PROTO / INVOKE, stack frames with ENTER / LEAVE, STRUCT arrays and a UNION, macros and conditional assembly, 19 modules with PUBLIC / EXTERN, string primitives (REP MOVSB, REPNE SCASB, REPE CMPSB), SETcc / CMOVcc, the FPU, and 2-D arrays with scaled-index addressing.

About 10,000 lines of assembly, 19 modules, 4 levels plus endless random ones.

🔗 Source code: https://github.com/hussnain-code/NightVault

What surprised me most: once you write BFS with nothing but registers and a WORD array as the queue, you never forget how it works. 😄

#Assembly #x86 #MASM #GameDev #ComputerArchitecture #BahriaUniversity #LowLevelProgramming #COAL

---

After posting: put the post link into `tools/make_docs.py` (`STUDENT["linkedin"]`) and run
`python tools/make_docs.py` and `python tools/make_zip.py` again.
