"""Generate the NIGHT VAULT documents (HTML + PDF via Microsoft Edge headless).

    python tools/make_docs.py              # writes docs/*.pdf and links.txt
    python tools/make_docs.py --keep-html  # also keeps the HTML sources

Edit the STUDENT block below once, then run the script again: the title page,
the proposal, the source listing and links.txt are all regenerated.
"""
import html, os, re, subprocess, sys, datetime

# ---------------------------------------------------------------------------
# EDIT THESE
STUDENT = {
    "name": "Muhammad Hussnain Arshad",
    "reg": "01-134251-057",
    "github_user": "hussnain-code",
    "linkedin": "______________________________ (added after posting)",
    "group": "________",
    "class": "BSCS 4 ____",
    "instructor": "______________________________",
}
# ---------------------------------------------------------------------------

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.dirname(__file__))
import diagrams  # noqa: E402

REPO = f"https://github.com/{STUDENT['github_user']}/NightVault"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
MODULE_ORDER = ["main", "engine", "font", "sprites", "rng", "level", "procgen", "pathfind",
                "guards", "player", "world", "light", "hack", "audio", "scores", "game",
                "ui", "launcher", "devconsole"]
MODULE_ROLE = {
    "main": "Entry point: working folder, seeds, crash handler, launcher/game loop",
    "engine": "SDL2 window, renderer, input, frame timing, drawing primitives, screenshots",
    "font": "Own 5x7 pixel font built into a texture; text drawing and measuring",
    "sprites": "29 sprites drawn as character grids, converted to an atlas texture",
    "rng": "Own LCG, FPU math (sin/cos tables, distance, angle), string helpers",
    "level": "Level file loader and parser, tile queries, DFS validation, map drawing",
    "procgen": "Random Heist: recursive-backtracking maze generator and item placement",
    "pathfind": "BFS shortest path with a queue; recursive flood fill for noise",
    "guards": "Guards and cameras: vision (line of sight), AI state machine, cones",
    "player": "Thief movement, collision, keycards and doors, pickups, lockers, cans",
    "world": "Alarm, lasers, particles, noise rings, toasts, thrown cans, items",
    "light": "Per-tile light map (darkness with the thief's torch) as a texture",
    "hack": "BIT-LOCK hacking minigame based on ROL / ROR / XOR",
    "audio": "Sound effects and music synthesised with the FPU, played by SDL_mixer",
    "scores": "High-score file, QuickSort, binary search, progress file with checksums",
    "game": "Main loop, screen state machine, level start/finish, scoring, test hooks",
    "ui": "Title, menu, level select, briefing, pause, results, scores, help, HUD",
    "launcher": "Irvine32 console launcher, hall of fame, colour level inspector",
    "devconsole": "Live developer console beside the game window, event log ring buffer",
}


def read(path):
    with open(os.path.join(ROOT, path), encoding="latin-1") as f:
        return f.read()


def procs_of(src):
    return re.findall(r"^(\w+)\s+PROC\b", src, re.M)


def proc_source(module, name):
    src = read(f"src/{module}.asm")
    m = re.search(rf"^(?:;[^\n]*\n)*{name}\s+PROC.*?^{name}\s+ENDP", src, re.M | re.S)
    return m.group(0) if m else f"; {name} not found"


def code(text):
    return f'<pre class="code">{html.escape(text)}</pre>'


def module_table():
    rows, total = [], 0
    for m in MODULE_ORDER:
        src = read(f"src/{m}.asm")
        n = src.count("\n")
        total += n
        rows.append(f"<tr><td><b>{m}.asm</b></td><td>{n}</td><td>{MODULE_ROLE[m]}</td></tr>")
    for inc in ["nightvault", "sdl2", "macros"]:
        n = read(f"include/{inc}.inc").count("\n")
        total += n
    return ("<table><tr><th>Module</th><th>Lines</th><th>Responsibility</th></tr>"
            + "".join(rows) + "</table>"), total


def proc_table():
    rows = []
    for m in MODULE_ORDER:
        ps = procs_of(read(f"src/{m}.asm"))
        rows.append(f"<tr><td><b>{m}.asm</b></td><td>{len(ps)}</td><td class='small'>{', '.join(ps)}</td></tr>")
    return "<table><tr><th>Module</th><th>#</th><th>Procedures</th></tr>" + "".join(rows) + "</table>"


def shots(items):
    out = []
    for f, cap in items:
        out.append(f'<figure><img src="screenshots/{f}"><figcaption>{cap}</figcaption></figure>')
    return "".join(out)


CSS = """
@page { size: A4; margin: 16mm 15mm 16mm 15mm; }
body { font-family: 'Segoe UI', Arial, sans-serif; font-size: 10.5pt; color: #111827; line-height: 1.45; }
h1 { font-size: 20pt; margin: 0 0 6px; }
h2 { font-size: 15pt; border-bottom: 2px solid #1d8a80; padding-bottom: 3px; margin-top: 26px; page-break-after: avoid; }
h3 { font-size: 12pt; margin: 16px 0 6px; page-break-after: avoid; }
table { border-collapse: collapse; width: 100%; margin: 8px 0 12px; font-size: 9.5pt; page-break-inside: auto; }
tr { page-break-inside: avoid; }
th, td { border: 1px solid #c7cdd8; padding: 4px 6px; vertical-align: top; text-align: left; }
th { background: #eef2fb; }
td.small, .small { font-size: 8.5pt; }
pre.code { font-family: Consolas, 'Courier New', monospace; font-size: 8pt; background: #f6f8fb;
           border: 1px solid #d8dee9; padding: 8px; white-space: pre-wrap; page-break-inside: auto; }
code { font-family: Consolas, monospace; font-size: 9pt; background: #f1f3f7; padding: 0 3px; }
figure { margin: 10px 0 16px; page-break-inside: avoid; }
figure img { width: 100%; border: 1px solid #c7cdd8; }
figcaption { font-size: 9pt; color: #4b5563; margin-top: 3px; }
.title { text-align: center; padding-top: 40mm; page-break-after: always; }
.title .big { font-size: 34pt; font-weight: 800; letter-spacing: 3px; color: #0f766e; }
.title .sub { font-size: 13pt; color: #374151; margin: 6px 0 30px; }
.title table { width: 70%; margin: 20px auto; font-size: 11pt; }
.pb { page-break-before: always; }
.note { background: #fff7e0; border-left: 4px solid #d99a00; padding: 6px 10px; font-size: 9.5pt; }
ul, ol { margin: 4px 0 8px 18px; padding-left: 8px; }
li { margin: 2px 0; }
"""


def page(title, body):
    return (f"<!DOCTYPE html><html><head><meta charset='utf-8'><title>{title}</title>"
            f"<style>{CSS}</style></head><body>{body}</body></html>")


def title_page(doc_title):
    s = STUDENT
    return f"""<div class="title">
<div class="small">Bahria University, Islamabad &middot; Department of Computer Science</div>
<div class="small">CEL324 &ndash; Computer Organization and Assembly Language Lab &middot; Fall 2026</div>
<div style="height:30mm"></div>
<div class="big">NIGHT VAULT</div>
<div class="sub">A top-down stealth heist game written in 32-bit x86 assembly (MASM)</div>
<div style="font-size:15pt;font-weight:600">{doc_title}</div>
<table>
<tr><th>Student</th><td>{s['name']}</td></tr>
<tr><th>Registration number</th><td>{s['reg']}</td></tr>
<tr><th>GitHub username</th><td>{s['github_user']}</td></tr>
<tr><th>Class / Group</th><td>{s['class']} &middot; Group {s['group']}</td></tr>
<tr><th>Lab instructor</th><td>{s['instructor']}</td></tr>
<tr><th>Repository</th><td>{REPO}</td></tr>
</table>
<div class="small">Environment: Visual Studio, MASM (ml.exe, 32-bit), Irvine32, SDL2 2.32 + SDL2_mixer 2.8</div>
</div>"""


REQUIREMENTS = [
    ("Data segment: variables, constants, strings, arrays, structures", "every module; <code>nightvault.inc</code> constants (EQU), <code>guards GUARD MAX_GUARDS DUP(&lt;&gt;)</code>"),
    ("Direct, indirect and indexed addressing", "<code>mov gameState, eax</code>; <code>[esi].px</code> (guards.asm); <code>levelMap[edx]</code>, <code>bldX[ebx*4]</code> (level.asm, ui.asm)"),
    ("MOV ADD SUB MUL DIV INC DEC", "Engine_EndFrame (MUL/DIV frame pacing), Light_Draw (alpha = dark*dist/radius), DrawLog ring index"),
    ("CMP JE JNE JG JL", "all modules, e.g. UpdateGuard state machine, Carve bounds checks"),
    ("LOOP, JMP, JECXZ", "HexOut and DrawLog (LOOP), TextWidth and BFS_FindPath path copy (JECXZ), Rng_Range"),
    ("PROC/ENDP/CALL/RET, register and stack parameters", "UpdateGuard (ESI = guard), UpdateCamera (EDI), CountWalls (ECX); Carve reads [ebp+8]/[ebp+12] and ends with RET 8"),
    ("PUSH / POP", "BFS_FindPath reverses the path through the stack; Carve; register saving"),
    ("Menu, input validation, clear output", "Launcher_Run (keys 1-5 checked with an unsigned range compare), UI_Menu/NavMenu, UI_NameEntry (character filter), Inspect (level 1-4)"),
    ("SHL SHR ROL ROR RCL RCR, AND OR", "Hack_Update (ROL/ROR the register), ProgressSum (RCL/RCR), TILE_SHIFT conversions, colour packing in DrawBackdrop, AND 0DFh upper-casing"),
    ("PROTO, INVOKE, ADDR", "<code>include/nightvault.inc</code> declares every procedure; INVOKE ... ADDR levelName etc."),
    ("Stack frames, parameters, local variables", "LOCAL arrays in Blocked (player.asm), DrawDisc, UI_Complete; manual frame in Carve"),
    ("2-D arrays of numbers and strings (base-index)", "levelMap/itemMap/noiseMap [row][col] via mTileIndex; menuItems, lvlNames, options, stateNames, levelBrief, logBuf"),
    ("String and compare operations", "MatchKeyword (REPE CMPSB), StrCopy/StrCat/IntToStr/TimeToStr, name entry"),
    ("Algorithms converted to assembly", "BFS, DFS, flood fill, maze backtracking, QuickSort, binary search, LCG, line of sight, Fisher-Yates shuffle"),
    ("Menu-driven procedures", "UI_Menu, UI_Pause, UI_LevelSelect, Launcher_Run, DispatchState"),
    ("MACRO/ENDM", "<code>macros.inc</code>: mTileIndex, mClamp, mAbs, mText, mTextC, mToast, mLog, mPlay, mKeyHeld; mRow (ui.asm, launcher.asm)"),
    ("IF / ELSE / ENDIF conditional assembly", "DEBUG_BUILD (F3 overlay, test hooks, F9 cheat) and ENABLE_SOUND switches"),
    ("STRUCT, UNION, arrays of structures", "GUARD, CAMERA, PARTICLE, RING, HISCORE arrays; COLOR32 UNION (argb / blue,green,red,alpha) in SetDrawColor"),
    ("USES, ENTER/LEAVE, LEA, scaled index", "USES on most procedures; ENTER 4,0 / LEAVE in Carve; <code>lea dst,[dst+dst*4]</code> in mTileIndex; <code>dirDX[edi*4]</code>"),
    ("Multiple modules, PUBLIC/EXTERN, own .inc", "19 .asm modules; PUBLIC in each; EXTERNDEF in nightvault.inc; EXTERN timeBonus/stealthPct in ui.asm; 3 own .inc files"),
    ("MOVSB STOSB LODSB SCASB CMPSB with REP", "Dev_Log and StrCopy (REP MOVSB), Engine_PollInput (REP STOSB), Font_Build/PutBanner (LODSB), ParseMap and FindDataFolder (REPNE SCASB), AnyKeyHit (REPE SCASB), MatchKeyword (REPE CMPSB)"),
    ("TEST, XOR, BT, BTS", "TryDoor/HUD (BT on keycards), Pickup (BTS), World_Update (XOR toggles lasers), AllSolved (XOR)"),
    ("XCHG", "Carve (Fisher-Yates shuffle), SwapRecords (QuickSort)"),
    ("SETcc, CMOVcc", "AnyKeyHit (SETNE), CountWalls (SETE), level select (SETA); mClamp (CMOVL/CMOVG), HUD alert colour, FollowPath"),
    ("FPU: FLD FADD FMUL FSTP", "Tone sound synthesis (audio.asm), Math_Init (FSINCOS), Math_Dist (FSQRT), Math_Angle (FPATAN), Game_FinishLevel score, DrawDisc"),
    ("Recursion: backtracking, flood fill, divide and conquer", "Carve (maze backtracking), NoiseFill (flood fill), QuickSort (divide and conquer), DrawTextLen (shadow pass)"),
    ("Sorting and searching", "QuickSort of the score table, Scores_Rank binary search, REPNE SCASB look-ups"),
    ("BFS / DFS with explicit queue / stack", "BFS_FindPath (WORD queue, parent array); Level_Validate (explicit dfsStack)"),
    ("Own LCG + Randomize / RandomRange", "Rng_Next (1103515245, 12345), UiRand (214013, 2531011); Randomize in main, RandomRange in World_Particles"),
    ("GetStdHandle, ReadConsoleInput, SetConsoleCursorPosition", "Launcher_Run / WaitKey, Dev_Init, At and GotoCR"),
    ("GetTickCount, CreateFile, ReadFile, WriteFile", "seeds and uptime; Level_LoadFile; Scores_Load/Save, Progress_Load/Save"),
    ("ReadKey, GetAsyncKeyState, Delay / Sleep", "AnyKey (ReadKey loop) in launcher; F12 in Engine_PollInput; Boot animation (Delay); Engine_EndFrame (Sleep)"),
]


def requirements_table():
    return ("<table><tr><th style='width:34%'>Requirement (brief, section 3)</th><th>Where it is used</th></tr>"
            + "".join(f"<tr><td>{a}</td><td>{b}</td></tr>" for a, b in REQUIREMENTS) + "</table>")


def documentation():
    mods, total = module_table()
    SHOTS = shots([("01_title.png", "Title screen &ndash; procedural skyline (own LCG), moon drawn with FPU square roots"),
        ("02_menu.png", "Main menu &ndash; 2-D string array, keyboard navigation"),
        ("03_level_select.png", "Level select &ndash; unlock progress from data\\progress.dat"),
        ("04_briefing.png", "Mission briefing &ndash; typewriter text and blueprint mini-map"),
        ("05_gameplay.png", "Gameplay &ndash; light map, guard vision cones, cameras, keycard pickup"),
        ("06_alarm.png", "Alarm &ndash; red lighting, guards chasing along BFS paths, laser grid"),
        ("07_hacking.png", "BIT-LOCK hacking &ndash; ROL / ROR registers until current XOR key = 0"),
        ("08_mission_complete.png", "Mission complete &ndash; stars, statistics and FPU score"),
        ("09_busted.png", "Caught by a guard"),
        ("10_hall_of_fame.png", "Hall of Fame &ndash; QuickSort + binary search, saved with checksum"),
        ("11_how_to_play.png", "How to play")])
    LAUNCH = shots([("12_launcher_boot.png", "Console launcher: boot screen with progress bar and subsystem check list (Delay)"),
        ("13_launcher_menu.png", "Console launcher: menu read with ReadConsoleInput, SYSTEM panel, skyline from RandomRange"),
        ("14_launcher_levels.png", "Level Inspector: level list with statistics read from the level files"),
        ("15_launcher_inspector.png", "Level Inspector: map drawn with SetConsoleCursorPosition and checked with a DFS"),
        ("16_launcher_controls.png", "Console launcher: controls and scoring rules")])
    body = title_page("Project Documentation")
    body += f"""
<h2>Contents</h2>
<ol>
<li>Title page</li><li>Problem description and objectives</li><li>Detailed explanation of the project</li>
<li>Design: modules, procedures and algorithms</li><li>Flow diagram of the program</li>
<li>Data structures and registers</li><li>Source code with comments (key procedures; full listing in the appendix)</li>
<li>Screenshots of every feature</li><li>Testing and results</li><li>Division of work</li>
<li>Limitations and future work</li><li>GitHub link, LinkedIn post link and references</li>
</ol>
<p>Appendix A: coverage of the mandatory requirements. Appendix B: complete source listing (separate PDF,
<i>NightVault_Source_Listing.pdf</i>).</p>

<h2 class="pb">2. Problem description and objectives</h2>
<p>The lab brief asks for a moderately complex 32-bit x86 assembly project that shows practical command of registers,
memory addressing, procedures, loops, conditional logic, arrays and the stack, built as clean modular code. Simple
menu-and-print programs are not accepted; a game or simulation with real logic is encouraged.</p>
<p><b>NIGHT VAULT</b> is a complete top-down stealth game. The player is a thief who must break into four buildings,
avoid guards and security cameras, collect keycards, hack the vault terminal, steal a diamond and escape. Everything
that makes it a game &ndash; artificial intelligence, path finding, line of sight, lighting, sound synthesis, file
handling, sorting, procedural level generation and the user interface &ndash; is written in MASM assembly. The SDL2
library is used only to open the window, upload pixels to the screen and play audio buffers.</p>
<h3>Objectives</h3>
<ol>
<li>Build a real-time game (60 frames per second) entirely in 32-bit assembly, split into well-defined modules.</li>
<li>Implement classic algorithms by hand: BFS path finding, DFS validation, recursive flood fill, recursive
backtracking maze generation, QuickSort and binary search, and an own linear congruential generator.</li>
<li>Use every mandatory language feature of the course naturally (Appendix A) rather than as isolated examples.</li>
<li>Store levels, high scores and progress in files with the Win32 API and protect saved data with checksums.</li>
<li>Give the project a professional presentation: pixel-art graphics, lighting, animated menus, synthesised sound,
a console launcher and a live developer console.</li>
</ol>

<h2>3. Detailed explanation of the project</h2>
<h3>3.1 How the game is played</h3>
<ul>
<li><b>Goal.</b> Enter the building, steal the diamond from the vault and leave through the green exit without being caught.</li>
<li><b>Keycards and doors.</b> Red, blue and yellow doors open only when the matching keycard has been collected
(the keycards are three bits of one variable, tested with <code>BT</code> and set with <code>BTS</code>).</li>
<li><b>Vault terminal.</b> Pressing E next to the terminal opens the BIT-LOCK minigame. Each row is a scrambled
byte that must be rotated left or right (the code really executes <code>ROL</code>/<code>ROR</code>) until
<code>current XOR key = 0</code>. Solving it opens every vault door; running out of time triggers the alarm.</li>
<li><b>Guards.</b> Each guard follows a patrol route, looks around at the waypoints and sees in a 70&deg; cone. Being
seen fills a suspicion meter; a guard becomes suspicious ("?"), investigates, and finally chases ("!") along a BFS
path. If it loses the player it searches the last known position, then goes back to patrolling.</li>
<li><b>Noise.</b> Walking makes footstep noise that spreads through rooms by flood fill (walls stop it); guards who
hear it come to investigate. Holding SHIFT sneaks silently. Thrown cans (Q) make a loud distraction.</li>
<li><b>Cameras and lasers.</b> Cameras sweep &plusmn;45&deg; and raise the alarm if the thief stays in view for about
a third of a second. Laser grids switch on and off; touching an active beam triggers the alarm.</li>
<li><b>Alarm.</b> During the alarm the light turns red, a siren plays and every guard runs to the alarm position.</li>
<li><b>Lockers.</b> The thief can hide in a locker; guards walk past unless they saw the player enter it.</li>
<li><b>Lighting.</b> The buildings are dark; the thief carries a small light and terminals, lasers, the exit and the
diamond glow. The light map is recalculated every frame (one value per tile) and drawn as a smooth texture.</li>
<li><b>Scoring.</b> Score = (loot + 5000 for the diamond + time bonus) &times; stealth multiplier (1.0, 1.2 with no
alarm, 1.5 if never spotted), calculated on the FPU. One to three stars are awarded and the best ten results are
kept in the Hall of Fame.</li>
</ul>
<h3>3.2 Content</h3>
<table><tr><th>Level</th><th>Name</th><th>Guards</th><th>Cameras</th><th>Lasers</th><th>Keycards</th><th>Hack rows</th><th>Par time</th></tr>
<tr><td>1</td><td>Pawn Shop</td><td>2</td><td>1</td><td>no</td><td>red</td><td>2</td><td>2:00</td></tr>
<tr><td>2</td><td>City Bank</td><td>3</td><td>2</td><td>yes</td><td>red, blue</td><td>3</td><td>2:30</td></tr>
<tr><td>3</td><td>The Museum</td><td>4</td><td>3</td><td>yes</td><td>red, yellow</td><td>3</td><td>3:00</td></tr>
<tr><td>4</td><td>Night Vault HQ</td><td>5</td><td>4</td><td>yes</td><td>red, blue, yellow</td><td>4</td><td>3:30</td></tr>
<tr><td>&ndash;</td><td>Random Heist</td><td>3&ndash;4</td><td>1</td><td>no</td><td>&ndash;</td><td>&ndash;</td><td>2:30</td></tr>
</table>
<p>Levels are plain text files (<code>levels\\levelN.txt</code>): 20 lines of 40 map characters followed by keyword
lines (NAME, BRIEF, PAR, DARK, LASER, HACK, GUARD, CAM). New levels can be added without changing the code.
<b>Random Heist</b> builds a new building every time with recursive backtracking.</p>
<h3>3.3 Screens and tools</h3>
<ul>
<li><b>Console launcher</b> (Irvine32): every page sits in a double-line frame that is centred in the console window
(<code>GetConsoleScreenBufferInfo</code>) and redrawn when the window is resized. It has a boot screen with a progress
bar, a block-letter logo with a drop shadow, a menu driven by <code>ReadConsoleInput</code> with a SYSTEM panel (unlocked
levels, best score) and a night skyline generated with <code>RandomRange</code>, a Hall of Fame table with medal colours,
a <b>Level Inspector</b> that lists the levels, prints any map in colour and checks it with a DFS, and a controls page.
Moving the selection only redraws the menu rows, so the screen does not flicker.</li>
<li><b>Game window</b> (SDL2, 1280&times;720, pixel art at 640&times;360): title screen with a procedurally generated
night skyline, main menu, level select with unlocks, mission briefing with typewriter text and a blueprint mini-map,
the game with its HUD, pause menu, hacking screen, BUSTED screen, mission complete screen with animated stars and
counting score, name entry, Hall of Fame and How to Play.</li>
<li><b>Developer console</b>: while the game runs, the text console shows FPS, frame number, state, player tile,
alert level, the AI state of every guard, the number of BFS searches and a timestamped event log.</li>
<li><b>Sound</b>: 17 effects and an 8-second music loop are generated at start-up with FPU sine, square and noise
oscillators; no sound files are needed.</li>
</ul>

<h2 class="pb">4. Design: modules, procedures and algorithms</h2>
<p>The program has {len(MODULE_ORDER)} assembly modules and 3 own include files, about {total:,} lines in total.
Every module includes <code>nightvault.inc</code>, which holds the constants, structures, the PROTO of every
procedure and EXTERNDEF declarations of the shared variables.</p>
{mods}
<h3>4.1 Procedures per module</h3>
{proc_table()}
<h3>4.2 Main algorithms</h3>
<p><b>BFS path finding</b> (<code>BFS_FindPath</code>, pathfind.asm)</p>
<ol class="small">
<li>Fill parent[0..799] with NO_PARENT (<code>REP STOSW</code>); parent[start] = start; queue = [start].</li>
<li>While the queue is not empty: dequeue tile t; stop if t = goal; for each of the four neighbours n that is inside
the map, not solid and has no parent: parent[n] = t, enqueue n.</li>
<li>If the goal has no parent return &minus;1. Otherwise walk back from goal to start pushing each tile on the stack,
then pop them into the guard's path array (the stack reverses the order).</li>
</ol>
<p><b>DFS level validation</b> (<code>Level_Validate</code>): explicit stack of tile indices from the start position;
doors count as passable; returns bit 0 = diamond reachable, bit 1 = exit reachable. Used by the Level Inspector.</p>
<p><b>Recursive flood fill</b> (<code>NoiseFill</code>): noise strength s at tile t; if t is opaque or noiseMap[t] &ge; s
return; noiseMap[t] = s; recurse into the four neighbours with s &minus; 1. Guards on marked tiles hear the sound.</p>
<p><b>Recursive backtracking maze</b> (<code>Carve</code>): mark the cell as floor; shuffle the four directions with
Fisher&ndash;Yates (<code>XCHG</code>, own LCG); for every direction whose cell two tiles away is still wall, remove the
wall in between and call Carve on that cell. Afterwards extra openings create loops and rooms.</p>
<p><b>QuickSort</b> (divide and conquer, Lomuto partition, descending) sorts the score table; <b>binary search</b>
(<code>Scores_Rank</code>) finds where a new score belongs, so a non-qualifying score is rejected in O(log n).</p>
<p><b>Line of sight</b> (<code>Vision_LOS</code>): march from the guard to the player in 16.16 fixed-point steps of
4 pixels and stop at the first opaque tile. <code>SeesPlayer</code> combines distance (<code>FSQRT</code>), angle
(<code>FPATAN</code>) and the field of view.</p>
<p><b>Linear congruential generator</b> (<code>Rng_Next</code>): seed = seed &times; 1103515245 + 12345; the result is
bits 16&ndash;30. Irvine's Randomize/RandomRange is used beside it for particle effects.</p>

<h2 class="pb">5. Flow diagram of the program</h2>
<p><b>Figure 1</b> shows the complete flow: start-up and the console launcher (A), the main loop of the game window (B)
and the work done in one frame of play (C).</p>
<figure>{diagrams.program_flow()}<figcaption>Figure 1 &ndash; program flow</figcaption></figure>
<figure class="pb">{diagrams.state_machine()}<figcaption>Figure 2 &ndash; screen state machine
(<code>gameState</code>, dispatched by <code>DispatchState</code> in game.asm)</figcaption></figure>
<h3>Guard AI state machine (UpdateGuard)</h3>
<table><tr><th>State</th><th>Behaviour</th><th>Leaves when</th></tr>
<tr><td>PATROL</td><td>FollowPath along the BFS path to the next waypoint at 1 px/frame</td><td>waypoint reached &rarr; WAIT; suspicion &ge; 30 &rarr; SUSPICIOUS</td></tr>
<tr><td>WAIT</td><td>looks 60&deg; left and right</td><td>timer ends &rarr; PATROL to the next waypoint</td></tr>
<tr><td>SUSPICIOUS</td><td>turns towards the last seen / heard position ("?")</td><td>timer ends &rarr; INVESTIGATE</td></tr>
<tr><td>INVESTIGATE</td><td>walks there along a BFS path</td><td>arrives &rarr; SEARCH; suspicion 100 &rarr; ALERT</td></tr>
<tr><td>ALERT</td><td>chases at 2 px/frame, re-plans every 15 frames ("!")</td><td>3 s without seeing the thief &rarr; SEARCH; touching &rarr; BUSTED</td></tr>
<tr><td>SEARCH</td><td>spins on the spot</td><td>timer ends &rarr; PATROL</td></tr></table>

<h2 class="pb">6. Data structures and registers</h2>
<h3>6.1 Structures and arrays</h3>
<table><tr><th>Name</th><th>Type</th><th>Purpose</th></tr>
<tr><td>levelMap, itemMap</td><td>BYTE [20][40] (2-D)</td><td>tile type and item of every map cell; index = row*40 + col (mTileIndex uses LEA, no MUL)</td></tr>
<tr><td>tileFlags</td><td>BYTE[16]</td><td>TF_SOLID / TF_OPAQUE / TF_DOOR bits per tile type (tested with TEST)</td></tr>
<tr><td>guards</td><td>GUARD[8]</td><td>position, angle, state, timer, suspicion, speed, 8 waypoints, BFS path WORD[400]</td></tr>
<tr><td>cameras</td><td>CAMERA[6]</td><td>tile, base angle, current angle, sweep direction, detection meter</td></tr>
<tr><td>particles, rings</td><td>PARTICLE[160], RING[8]</td><td>visual effects (24.8 fixed-point velocity)</td></tr>
<tr><td>hiScores</td><td>HISCORE[10]</td><td>name[12], score, level, stars &ndash; saved in data\\highscores.dat with magic "NVHS" and an XOR/ROL checksum</td></tr>
<tr><td>COLOR32</td><td>UNION</td><td>one DWORD <i>argb</i> overlapped with the four bytes blue/green/red/alpha</td></tr>
<tr><td>bfsQueue, bfsParent</td><td>WORD[800] each</td><td>BFS queue and parent links</td></tr>
<tr><td>dfsStack, dfsSeen</td><td>WORD[800], BYTE[800]</td><td>explicit DFS stack for level validation</td></tr>
<tr><td>noiseMap</td><td>BYTE[800]</td><td>result of the noise flood fill</td></tr>
<tr><td>sinTab, cosTab</td><td>REAL4[360]</td><td>trigonometry tables built once with FSINCOS</td></tr>
<tr><td>menuItems, lvlNames, options, stateNames, guardNames, keyNames, levelBrief</td><td>2-D string arrays (fixed row width)</td><td>menus and labels; row address = base + row*width (SHL for widths 16/32/64)</td></tr>
<tr><td>logBuf</td><td>BYTE [10][64] ring buffer</td><td>developer console event log (REP MOVSB)</td></tr>
<tr><td>hackKey, hackCur</td><td>BYTE[4]</td><td>BIT-LOCK target and current registers</td></tr>
</table>
<h3>6.2 Register conventions</h3>
<table><tr><th>Register</th><th>Use</th></tr>
<tr><td>EAX</td><td>return value of every procedure (tile index, boolean, length, rank &hellip;); MUL/DIV operand</td></tr>
<tr><td>EBX, ESI, EDI</td><td>preserved across calls (saved with USES); loop indices and pointers</td></tr>
<tr><td>ESI</td><td>register parameter: pointer to the current GUARD in UpdateGuard, FollowPath, PlanPath (ASSUME esi:PTR GUARD); source of string instructions</td></tr>
<tr><td>EDI</td><td>register parameter: pointer to the current CAMERA in UpdateCamera; destination of STOSB/MOVSB</td></tr>
<tr><td>ECX</td><td>counter for LOOP, REP and JECXZ; register parameter of CountWalls</td></tr>
<tr><td>EDX</td><td>high half / remainder of MUL and DIV (tile index &rarr; x = remainder, y = quotient)</td></tr>
<tr><td>EBP</td><td>stack frame base: [ebp+8], [ebp+12] parameters and [ebp-4] local in Carve</td></tr>
<tr><td>ST(0)&ndash;ST(1)</td><td>FPU stack for distances, angles, sound waves and the score</td></tr>
</table>

<h2 class="pb">7. Source code with comments (key procedures)</h2>
<p>Every module starts with a header comment that names the repository and explains the module. The complete commented
source code is printed in <b>Appendix B</b> (NightVault_Source_Listing.pdf). The procedures below are the heart of the
algorithms.</p>
<h3>7.1 Own random number generator (rng.asm)</h3>{code(proc_source('rng', 'Rng_Next'))}
<h3>7.2 Recursive flood fill of noise (pathfind.asm)</h3>{code(proc_source('pathfind', 'NoiseFill'))}
<h3>7.3 Recursive backtracking maze with ENTER/LEAVE (procgen.asm)</h3>{code(proc_source('procgen', 'Carve'))}
<h3>7.4 QuickSort and binary search (scores.asm)</h3>{code(proc_source('scores', 'QuickSort'))}{code(proc_source('scores', 'Scores_Rank'))}
<h3>7.5 Score on the FPU (game.asm)</h3>{code(proc_source('game', 'Game_FinishLevel'))}
<h3>7.6 Checksum with rotate-through-carry (scores.asm)</h3>{code(proc_source('scores', 'ProgressSum'))}

<h2 class="pb">8. Screenshots of every feature</h2>
{SHOTS}
<h3>Console launcher (Irvine32 text mode)</h3>
{LAUNCH}

<h2 class="pb">9. Testing and results</h2>
<p>Besides manual play testing, several automated checks were built so that every change could be verified quickly.</p>
<table><tr><th>Test</th><th>Method</th><th>Result</th></tr>
<tr><td>Assembly of all modules</td><td><code>build.bat</code> and the Visual Studio solution (ml /W3)</td><td>all 19 modules assemble and link; Debug|x86 builds in VS</td></tr>
<tr><td>Level files</td><td><code>tools/check_levels.py</code>: size, closed walls, keys before doors, diamond and exit reachable, guard routes reachable, cameras on floor</td><td>4 / 4 levels pass</td></tr>
<tr><td>Full play-through of each level</td><td>scripted input (NV_KEYS, generated by <code>tools/autoplay.py</code> from BFS paths) presses the real keys: keycards, doors, terminal hack, vault, diamond, exit; NV_TRACE logs the state every 30 frames</td><td>levels 1&ndash;4 reach MISSION COMPLETE (frames 990, 1200, 1140, 1650)</td></tr>
<tr><td>Random Heist stability</td><td>15 generated levels in a row</td><td>no crash (after fixing bug 1 below)</td></tr>
<tr><td>Long run</td><td>each level running 30 s with the AI active</td><td>no crash, guards patrol all waypoints</td></tr>
<tr><td>Console launcher</td><td>keys sent to the console with WriteConsoleInput; screen read back</td><td>menu, hall of fame, inspector (DFS: diamond and exit reachable), exit; game opened and closed twice from the launcher</td></tr>
<tr><td>High scores and progress</td><td>finish level 1, ENTER, name, ENTER</td><td>highscores.dat (36 bytes) and progress.dat written; level 2 unlocked; table shows the new record</td></tr>
<tr><td>Score formula</td><td>(0 + 5000 + 1041) &times; 1.2</td><td>7249 shown, as expected</td></tr>
</table>
<h3>Bugs found by testing and fixed</h3>
<ol>
<li><b>Random Heist crashed</b> (access violation). The crash handler printed the address; the link map pointed to
Procgen_Generate: <code>Rng_Range</code> changed ECX, which was still the tile index of the locker loop. Fixed by
saving ECX around the call.</li>
<li><b>Guards did not move.</b> FollowPath "snapped" to the tile under the guard's centre whenever it was between tiles,
which pulled it back after every 1-pixel step. Fixed with a separate <code>snapTile</code> field set only when a path is planned.</li>
<li>Menu highlight bar drawn at y = 0 and missing LOCKED/AVAILABLE labels: EAX/ECX were reused after an INVOKE that
changed them.</li>
<li>Briefing text wider than its panel; hacking hex value overlapping the XOR bits; alarm overlay too strong &ndash; layout fixes.</li>
</ol>

<h2>10. Division of work</h2>
<p class="note">The brief specifies groups of two. This project was developed by one student,
<b>{STUDENT['name']}</b> ({STUDENT['reg']}), who designed and implemented all modules, levels, tools and
documentation. [Replace this note with the instructor's approval for working alone, or with the division between
the two members.]</p>
<table><tr><th>Part</th><th>Modules</th></tr>
<tr><td>Engine, graphics, font, sprites, lighting</td><td>engine, font, sprites, light</td></tr>
<tr><td>Game logic and AI</td><td>player, guards, pathfind, world, hack, game</td></tr>
<tr><td>Data, files, algorithms</td><td>level, procgen, scores, rng</td></tr>
<tr><td>Interface, sound, console</td><td>ui, audio, launcher, devconsole, main</td></tr>
<tr><td>Levels, tools, testing, documentation</td><td>levels/*.txt, tools/*.py, docs</td></tr></table>

<h2>11. Limitations and future work</h2>
<ul>
<li>Windows only; SDL2.dll and SDL2_mixer.dll must be next to the executable (they are in <code>bin\\</code>).</li>
<li>Maps are fixed at 40 &times; 20 tiles; guards cannot open locked doors and do not communicate with each other.</li>
<li>Random Heist levels have no keycards, lasers or vault doors yet.</li>
<li>No in-game settings (volume, key bindings, window size) and no saving in the middle of a level.</li>
<li>Future work: a level editor inside the launcher, guards calling each other by radio, more gadgets, gamepad
support, and settings stored in a file.</li>
</ul>

<h2>12. Links and references</h2>
<ul>
<li>GitHub repository: <b>{REPO}</b></li>
<li>LinkedIn post: <b>{STUDENT['linkedin']}</b></li>
</ul>
<ol class="small">
<li>K. R. Irvine, <i>Assembly Language for x86 Processors</i>, 8th ed., Pearson &ndash; Irvine32 library and MASM reference.</li>
<li>Intel 64 and IA-32 Architectures Software Developer's Manual, Volume 2 (instruction set reference).</li>
<li>Microsoft Learn &ndash; MASM directives reference; Win32 console and file API documentation.</li>
<li>SDL 2.0 documentation, libsdl.org (SDL2 2.32, zlib licence); SDL_mixer 2.8 documentation.</li>
<li>T. H. Cormen et al., <i>Introduction to Algorithms</i> &ndash; BFS, DFS, QuickSort, binary search.</li>
<li>D. E. Knuth, <i>The Art of Computer Programming</i>, Vol. 2 &ndash; linear congruential generators.</li>
</ol>

<h2 class="pb">Appendix A &ndash; coverage of the mandatory requirements</h2>
{requirements_table()}
"""
    return page("NIGHT VAULT - Documentation", body)


def source_listing():
    parts = [title_page("Appendix B &ndash; Source Code Listing")]
    files = ([f"include/{n}.inc" for n in ("nightvault", "sdl2", "macros")]
             + [f"src/{m}.asm" for m in MODULE_ORDER])
    parts.append("<h2>Files</h2><ol>" + "".join(f"<li>{f}</li>" for f in files) + "</ol>")
    for f in files:
        parts.append(f'<h2 class="pb">{f}</h2>{code(read(f))}')
    return page("NIGHT VAULT - Source listing", "".join(parts))


def proposal():
    s = STUDENT
    body = title_page("Phase 1 &ndash; Project Proposal")
    body += f"""
<h2>1. Project title</h2>
<p><b>NIGHT VAULT</b> &ndash; a top-down stealth heist game in 32-bit x86 assembly (MASM + Irvine32, SDL2 for the window).</p>
<h2>2. Group members</h2>
<table><tr><th>Name</th><th>Registration number</th><th>GitHub username</th></tr>
<tr><td>{s['name']}</td><td>{s['reg']}</td><td>{s['github_user']}</td></tr></table>
<p class="note">Working alone &ndash; to be approved by the instructor (the brief specifies two members).</p>
<h2>3. Project idea</h2>
<p>The player is a thief who must break into a building at night, steal a diamond from the vault and escape. Guards
patrol fixed routes and see in a cone; cameras sweep the corridors; laser grids switch on and off. The thief collects
keycards to open coloured doors, hides in lockers, throws cans to distract guards and hacks the vault terminal in a
bit-rotation puzzle. Guards that become suspicious investigate noises and chase the thief using BFS path finding.</p>
<p><b>Why it is interesting:</b> it is a real-time game with real logic (artificial intelligence, path finding, line of
sight, lighting) rather than a menu-and-print program, and almost every mandatory concept of the course appears in it
for a practical reason &ndash; for example the hacking puzzle is literally ROL/ROR on a byte, keycards are bits tested
with BT/BTS, and the high-score table is sorted with QuickSort and searched with binary search.</p>
<h2>4. Objectives</h2>
<ol><li>Build a complete real-time game in modular 32-bit assembly.</li>
<li>Implement BFS, DFS, recursive flood fill, recursive backtracking, QuickSort, binary search and an own LCG by hand.</li>
<li>Use Win32 file I/O for levels, high scores and progress, with checksums against editing.</li>
<li>Present it professionally: pixel-art graphics, lighting, animated menus, synthesised sound, a console launcher.</li></ol>
<h2>5. Features and modules</h2>
<table><tr><th>Feature</th><th>Module(s)</th></tr>
<tr><td>Window, rendering, input, frame timing</td><td>engine.asm, font.asm, sprites.asm</td></tr>
<tr><td>Level files, parser, DFS validation</td><td>level.asm</td></tr>
<tr><td>Player movement, doors, keycards, items, lockers</td><td>player.asm, world.asm</td></tr>
<tr><td>Guards and cameras: vision, AI state machine, BFS chase</td><td>guards.asm, pathfind.asm</td></tr>
<tr><td>Noise propagation (recursive flood fill)</td><td>pathfind.asm</td></tr>
<tr><td>Light map and alarm effects</td><td>light.asm, world.asm</td></tr>
<tr><td>BIT-LOCK hacking minigame (ROL/ROR/XOR)</td><td>hack.asm</td></tr>
<tr><td>Random levels (recursive backtracking)</td><td>procgen.asm, rng.asm</td></tr>
<tr><td>High scores, QuickSort, binary search, progress</td><td>scores.asm</td></tr>
<tr><td>Menus, briefing, HUD, results, name entry</td><td>ui.asm, game.asm</td></tr>
<tr><td>Sound effects and music (FPU synthesis)</td><td>audio.asm</td></tr>
<tr><td>Console launcher and developer console</td><td>launcher.asm, devconsole.asm, main.asm</td></tr></table>
<h2>6. Technical details</h2>
<ul>
<li><b>Assembly concepts:</b> PROC with register and stack parameters, LOCAL variables and stack frames (ENTER/LEAVE),
PROTO/INVOKE/ADDR, STRUCT arrays (guards, cameras, scores) and a UNION (colour), macros, conditional assembly
(debug and sound switches), multiple modules with PUBLIC/EXTERN and own .inc files, string primitives with REP,
BT/BTS/TEST/XOR, SETcc/CMOVcc, shifts and rotates including RCL/RCR, the FPU, scaled-index addressing.</li>
<li><b>Irvine32 procedures:</b> Clrscr, SetTextColor, WriteString, WriteDec, WriteChar, WriteHex, Crlf,
ReadKey, Delay, Randomize, RandomRange, Str_length, CreateOutputFile, WriteToFile, CloseFile.</li>
<li><b>Win32 API:</b> GetStdHandle, ReadConsoleInput, SetConsoleCursorPosition, SetConsoleCursorInfo, GetTickCount,
CreateFile, ReadFile, WriteFile, CloseHandle, GetAsyncKeyState, Sleep, GetEnvironmentVariable.</li>
<li><b>Input/output:</b> the launcher reads console key events; the game reads the keyboard state every frame
(non-blocking); output is drawn into a 640&times;360 canvas scaled to 1280&times;720; the console shows live debug data.</li>
<li><b>Memory and data:</b> 2-D BYTE arrays for the map and items, WORD arrays for the BFS queue and paths, fixed-width
2-D string tables, a ring buffer for the log, binary files with a magic number and checksum.</li>
</ul>
<h2>7. Complexity justification and division of work</h2>
<p>The project combines real-time simulation, five classic algorithms, artificial intelligence, file formats, sound
synthesis and a full user interface in about 10,000 lines of assembly across 19 modules, which is well above the level
of the examples in the brief (Pac-Man with BFS, Minesweeper with flood fill).</p>
<p>Division of work: single developer &ndash; engine and graphics; game logic and AI; data, files and algorithms;
interface, sound and console; levels, testing and documentation.</p>
<h2>8. Timeline</h2>
<table><tr><th>Phase</th><th>Date</th><th>Planned work</th></tr>
<tr><td>1 &ndash; Proposal</td><td>24 Nov 2026</td><td>proposal, repository, engine window and sprite tests</td></tr>
<tr><td>2 &ndash; Half-work show</td><td>1 Dec 2026</td><td>menus, level loading, player movement, guards patrolling, launcher</td></tr>
<tr><td>3 &ndash; Completion</td><td>1&ndash;14 Dec 2026</td><td>AI chase and noise, hacking, scoring, high scores, random levels, sound, documentation</td></tr>
<tr><td>4 &ndash; Presentation</td><td>15 Dec 2026</td><td>presentation and viva in the lab</td></tr></table>
<h2>9. References and repository</h2>
<p>Repository: <b>{REPO}</b></p>
<ol class="small"><li>K. R. Irvine, <i>Assembly Language for x86 Processors</i>, Pearson.</li>
<li>Intel 64 and IA-32 Architectures Software Developer's Manual.</li>
<li>SDL 2.0 and SDL_mixer documentation, libsdl.org.</li>
<li>Cormen et al., <i>Introduction to Algorithms</i>.</li></ol>
"""
    return page("NIGHT VAULT - Proposal", body)


def to_pdf(html_name, pdf_name):
    src = os.path.join(ROOT, "docs", html_name)
    dst = os.path.join(ROOT, "docs", pdf_name)
    if not os.path.exists(EDGE):
        print("  (Edge not found - open the HTML file and print it to PDF)")
        return False
    if os.path.exists(dst):
        os.remove(dst)
    subprocess.run([EDGE, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={dst}", "file:///" + src.replace("\\", "/")],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
    ok = os.path.exists(dst)
    print(f"  {pdf_name}: {os.path.getsize(dst)//1024} KB" if ok else f"  {pdf_name} FAILED")
    return ok


def main():
    docs = os.path.join(ROOT, "docs")
    for name, fn in [("NightVault_Documentation.html", documentation),
                     ("NightVault_Source_Listing.html", source_listing),
                     ("NightVault_Proposal.html", proposal)]:
        with open(os.path.join(docs, name), "w", encoding="utf-8") as f:
            f.write(fn())
        print("wrote", name)
        if to_pdf(name, name.replace(".html", ".pdf")) and "--keep-html" not in sys.argv:
            os.remove(os.path.join(docs, name))     # the PDF is the deliverable
    with open(os.path.join(ROOT, "links.txt"), "w", encoding="utf-8") as f:
        f.write(f"NIGHT VAULT - COAL Lab Project ({STUDENT['name']}, {STUDENT['reg']})\n")
        f.write(f"GitHub repository : {REPO}\n")
        f.write(f"LinkedIn post     : {STUDENT['linkedin']}\n")
    print("wrote links.txt")


if __name__ == "__main__":
    main()
