# NIGHT VAULT

**A top-down stealth heist game written in 32-bit x86 assembly (MASM).**
Sneak past guards and cameras, collect keycards, hack the vault with a bit-rotation puzzle, steal the diamond and get out unseen.

COAL Lab semester project (CEL324, Computer Organization and Assembly Language Lab), Bahria University Islamabad, Fall 2026.

![Gameplay](docs/screenshots/05_gameplay.png)

| | |
|---|---|
| ![Title](docs/screenshots/01_title.png) | ![Briefing](docs/screenshots/04_briefing.png) |
| ![Alarm](docs/screenshots/06_alarm.png) | ![Hacking](docs/screenshots/07_hacking.png) |
| ![Mission complete](docs/screenshots/08_mission_complete.png) | ![Hall of fame](docs/screenshots/10_hall_of_fame.png) |
| ![Console launcher](docs/screenshots/13_launcher_menu.png) | ![Level inspector](docs/screenshots/15_launcher_inspector.png) |

## Features

- **Guard AI**: patrol routes, 70° vision cones with line of sight, suspicion meter, investigate, chase along **BFS** paths, search.
- **Noise**: footsteps spread through rooms with a **recursive flood fill**; sneak with SHIFT or throw cans to distract guards.
- **Security**: sweeping cameras, timed laser grids, alarms that send every guard to you.
- **BIT-LOCK hacking**: rotate each byte with real `ROL` / `ROR` until `current XOR key = 0`.
- **Lighting**: the building is dark; a light map follows the thief, and terminals, lasers and the diamond glow.
- **4 hand-made levels + Random Heist**: endless buildings generated with **recursive backtracking**.
- **Scoring**: an FPU score formula, 1–3 stars, and a Hall of Fame sorted with **QuickSort** and ranked with **binary search**. Scores and progress are saved with checksums.
- **Synthesised sound**: 17 effects and a music loop generated at start-up on the FPU. There are no audio files.
- **Console launcher** (Irvine32): a framed, centred text UI with a boot screen, menu read with `ReadConsoleInput`, a Hall of Fame table, and a **Level Inspector** that prints a level in colour and checks it with a **DFS**.
- **Developer console**: live FPS, game state, AI state of every guard, BFS counter and an event log beside the game window.

Everything is written in assembly: AI, path finding, lighting, sound synthesis, file formats and the UI. SDL2 is only used to open the window, show the pixels and play audio buffers.

## Controls

| Key | Action |
|---|---|
| WASD / arrow keys | move |
| SHIFT | sneak (silent) |
| E | hide in a locker / use the terminal |
| Q | throw a can |
| P / ESC | pause |
| M | mute |
| F12 | screenshot |
| F3 | debug overlay (guard BFS paths) |

## Building

Requirements: Windows, **Visual Studio** with *Desktop development with C++* (it includes MASM), and the **Irvine32** library in `C:\Irvine`.
SDL2 2.32 and SDL2_mixer 2.8 are already included (`lib\` for linking, `bin\` for the DLLs).

- **Visual Studio**: open `NightVault.sln`, select *Debug | x86*, and build. Run it with F5; the working folder is the project folder.
- **Command line**: run `build.bat`. The output is `bin\NightVault.exe`.

If Irvine32 is somewhere else, set `IRVINE=path` before running `build.bat`, or change `IrvineDir` in the project.

## Project layout

```
NightVault/
├─ src/            19 assembly modules (main, engine, font, sprites, rng, level, procgen,
│                  pathfind, guards, player, world, light, hack, audio, scores, game, ui,
│                  launcher, devconsole)
├─ include/        nightvault.inc (constants, structures, PROTOs), sdl2.inc, macros.inc
├─ levels/         level1..4.txt (40x20 map + NAME/BRIEF/PAR/DARK/LASER/HACK/GUARD/CAM)
├─ bin/            NightVault.exe, SDL2.dll, SDL2_mixer.dll
├─ lib/            SDL2.lib, SDL2_mixer.lib (+ licences)
├─ docs/           documentation, proposal, source listing (HTML + PDF), screenshots
├─ tools/          level checker, autoplay test script, document generator
├─ build.bat       command-line build
└─ NightVault.sln  Visual Studio solution
```

## Assembly concepts used

Procedures with register and stack parameters · `PROTO`/`INVOKE`/`ADDR` · `LOCAL` variables and `ENTER`/`LEAVE` stack frames · `STRUCT` arrays and a `UNION` · macros and conditional assembly · 19 modules with `PUBLIC`/`EXTERN` and their own include files · `REP MOVSB/STOSB`, `LODSB`, `REPNE SCASB`, `REPE CMPSB` · `BT`/`BTS`/`TEST`/`XOR` · `XCHG` · `SETcc`/`CMOVcc` · `SHL SHR SAR ROL ROR RCL RCR` · the FPU (`FSQRT`, `FPATAN`, `FSINCOS`, `FMUL`, …) · 2-D arrays of numbers and strings with scaled-index addressing · BFS with a queue · DFS with an explicit stack · recursive flood fill, backtracking and QuickSort · binary search · own LCG next to Irvine's `Randomize`/`RandomRange` · Win32 console and file API.

The full requirement-by-requirement table is in Appendix A of [docs/NightVault_Documentation.pdf](docs/NightVault_Documentation.pdf).

## Testing tools

- `python tools/check_levels.py` checks every level file. A level passes if keycards come before their doors, the diamond and exit can be reached, and the guard routes are valid.
- `tools/autoplay.py` turns BFS paths into a keyboard script. The game replays it through the `NV_KEYS` environment variable in debug builds, so every level can be played through automatically.
- `NV_LEVEL`, `NV_STATE`, `NV_SHOT`, `NV_GHOST` and `NV_TRACE` start a level directly, open a screen, take a screenshot, make the thief invisible to guards, or write a trace log.

## Credits

- Code, pixel art, levels and sound design: **Muhammad Hussnain Arshad** (01-134251-057), BSCS, Bahria University Islamabad.
- [SDL2](https://libsdl.org) and SDL2_mixer are used under the zlib licence (see `lib/LICENSE-*.txt`).
- Irvine32 library from Kip R. Irvine, *Assembly Language for x86 Processors*.

Repository: https://github.com/hussnain-code/NightVault  
LinkedIn post: https://lnkd.in/p/dn7Mv_z2
