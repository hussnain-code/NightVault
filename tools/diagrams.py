"""SVG diagrams for the NIGHT VAULT documentation (imported by make_docs.py)."""

FONT = "font-family:Segoe UI,Arial,sans-serif"


class Svg:
    def __init__(self, w, h):
        self.w, self.h, self.items = w, h, []

    def box(self, x, y, w, h, text, kind="proc"):
        fill = {"start": "#1f6f5c", "proc": "#eef2fb", "io": "#fff4dc",
                "dec": "#fde8ec", "loop": "#e3f6f4"}[kind]
        stroke = {"start": "#1f6f5c", "proc": "#3b4f8f", "io": "#b07a10",
                  "dec": "#b3263e", "loop": "#1d8a80"}[kind]
        color = "#ffffff" if kind == "start" else "#111827"
        if kind == "dec":
            cx, cy = x + w / 2, y + h / 2
            self.items.append(f'<polygon points="{cx},{y} {x+w},{cy} {cx},{y+h} {x},{cy}" '
                              f'fill="{fill}" stroke="{stroke}" stroke-width="1.5"/>')
        else:
            r = h / 2 if kind == "start" else 6
            self.items.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" '
                              f'fill="{fill}" stroke="{stroke}" stroke-width="1.5"/>')
        lines = text.split("\n")
        y0 = y + h / 2 - (len(lines) - 1) * 7.5
        for i, t in enumerate(lines):
            weight = "600" if i == 0 else "400"
            self.items.append(f'<text x="{x+w/2}" y="{y0+i*15+4}" text-anchor="middle" '
                              f'style="{FONT};font-size:12px;font-weight:{weight}" fill="{color}">{t}</text>')
        return (x, y, w, h)

    def arrow(self, pts, label=None, lx=None, ly=None):
        d = " ".join(f"{'M' if i == 0 else 'L'}{px},{py}" for i, (px, py) in enumerate(pts))
        self.items.append(f'<path d="{d}" fill="none" stroke="#4b5563" stroke-width="1.4" marker-end="url(#ah)"/>')
        if label:
            if lx is None:
                (ax, ay), (bx, by) = pts[0], pts[1]
                lx, ly = (ax + bx) / 2 + 6, (ay + by) / 2 - 4
            self.items.append(f'<text x="{lx}" y="{ly}" style="{FONT};font-size:11px;font-style:italic" fill="#6b7280">{label}</text>')

    def text(self, x, y, t, size=13, weight="700", color="#111827", anchor="start"):
        self.items.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" style="{FONT};font-size:{size}px;font-weight:{weight}" fill="{color}">{t}</text>')

    def render(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.w} {self.h}" width="100%">'
                '<defs><marker id="ah" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">'
                '<path d="M0,0 L10,5 L0,10 z" fill="#4b5563"/></marker></defs>'
                + "".join(self.items) + "</svg>")


def bottom(b): return (b[0] + b[2] / 2, b[1] + b[3])
def top(b): return (b[0] + b[2] / 2, b[1])
def left(b): return (b[0], b[1] + b[3] / 2)
def right(b): return (b[0] + b[2], b[1] + b[3] / 2)


def program_flow():
    s = Svg(900, 1010)
    s.text(20, 24, "A. Program start and console launcher (main.asm, launcher.asm)", 13)
    s.text(470, 24, "B. Game_Run main loop (game.asm, engine.asm)", 13)
    # ---- left column ----
    st = s.box(110, 40, 200, 34, "START  main", "start")
    ini = s.box(60, 96, 300, 62, "Initialise\nSetUnhandledExceptionFilter, FindDataFolder\nRandomize, Rng_Seed(GetTickCount), Math_Init")
    tst = s.box(110, 180, 200, 70, "NV_LEVEL / NV_STATE\nset? (test run)", "dec")
    lau = s.box(60, 276, 300, 62, "Launcher_Run\nboot animation (Delay), block-letter logo\nmenu read with ReadConsoleInput", "io")
    ch = s.box(110, 362, 200, 64, "menu choice?", "dec")
    opts = [("1  Play  ->  Game_Run (B)", "loop"), ("2  Hall of Fame (Scores_Load)", "io"),
            ("3  Level Inspector (Level_Load + DFS)", "io"), ("4  Controls (ReadKey loop)", "io"),
            ("5 / ESC  Exit", "proc")]
    boxes = []
    for i, (t, k) in enumerate(opts):
        boxes.append(s.box(100, 450 + i * 48, 250, 34, t, k))
    end = s.box(125, 712, 200, 34, "ExitProcess 0", "start")
    s.arrow([bottom(st), top(ini)])
    s.arrow([bottom(ini), top(tst)])
    s.arrow([bottom(tst), top(lau)], "no")
    s.arrow([right(tst), (430, 215), (430, 92), (470, 92)], "yes", 436, 160)
    s.arrow([bottom(lau), top(ch)])
    s.items.append('<path d="M110,394 L70,394 L70,659" fill="none" stroke="#4b5563" stroke-width="1.4"/>')
    for b_ in boxes:
        s.arrow([(70, b_[1] + 17), (100, b_[1] + 17)])
    s.items.append('<path d="M350,467 L400,467 L400,611 L350,611 M350,515 L400,515 M350,563 L400,563" fill="none" stroke="#4b5563" stroke-width="1.4"/>')
    s.arrow([(400, 467), (400, 307), (360, 307)], "back to launcher", 404, 400)
    s.arrow([bottom(boxes[4]), top(end)])
    # ---- right column ----
    ei = s.box(470, 40, 400, 62, "Engine_Init\nSDL window 1280x720, renderer, logical 640x360\nSprites_Build, Font_Build, Light_Init")
    ai = s.box(470, 122, 400, 46, "Audio_Init + music, Scores_Load, Progress_Load\nDev_Init (developer console), state = TITLE")
    pi = s.box(470, 192, 400, 46, "Engine_PollInput\nSDL events, keyPressed[], F12 screenshot", "io")
    cl = s.box(570, 258, 200, 64, "window closed?", "dec")
    gk = s.box(470, 344, 400, 34, "global keys:  M = mute,  F3 = debug overlay")
    bf = s.box(470, 398, 400, 34, "Engine_BeginFrame  (clear to background colour)")
    ds = s.box(470, 452, 400, 62, "DispatchState\nupdate + draw the current screen\n(see state machine, figure 2)", "loop")
    ef = s.box(470, 534, 400, 46, "Engine_EndFrame\npresent, FPS counter, 60 FPS pacing with Sleep")
    dv = s.box(470, 600, 400, 34, "every 30 frames: Dev_Update (SetConsoleCursorPosition)", "io")
    qq = s.box(570, 654, 200, 64, "state = QUIT?", "dec")
    sd = s.box(470, 742, 400, 46, "Audio_Shutdown, Engine_Shutdown\nreturn to the launcher", "start")
    s.arrow([bottom(ei), top(ai)])
    s.arrow([bottom(ai), top(pi)])
    s.arrow([bottom(pi), top(cl)])
    s.arrow([bottom(cl), top(gk)], "no")
    s.arrow([right(cl), (890, 290), (890, 765), (870, 765)], "yes", 852, 284)
    s.arrow([bottom(gk), top(bf)])
    s.arrow([bottom(bf), top(ds)])
    s.arrow([bottom(ds), top(ef)])
    s.arrow([bottom(ef), top(dv)])
    s.arrow([bottom(dv), top(qq)])
    s.arrow([bottom(qq), top(sd)], "yes")
    s.arrow([left(qq), (450, 686), (450, 215), (470, 215)], "no - next frame", 372, 700)
    # ---- one PLAY frame ----
    s.text(20, 790, "C. One frame of the PLAY state (UpdatePlay + Game_DrawScene)", 13)
    steps = [("Player_Update", "WASD/SHIFT, Blocked, TryDoor,\nPickup, footstep Noise_Emit"),
             ("Guards_Update", "SeesPlayer (FPU), suspicion,\nstate machine, BFS paths"),
             ("World_Update", "lasers (XOR), alarm timer,\nparticles, rings, thrown can"),
             ("Draw", "Level, items, player, guards,\nLight_Draw, cones, lasers, HUD")]
    x = 20
    prev = None
    for title, sub in steps:
        b = s.box(x, 806, 205, 64, f"{title}\n{sub.splitlines()[0]}\n{sub.splitlines()[1]}", "loop" if title != "Draw" else "proc")
        if prev:
            s.arrow([right(prev), left(b)])
        prev = b
        x += 217
    s.text(20, 892, "caught by a guard -> BUSTED;  thief on the exit with the diamond -> Game_FinishLevel -> COMPLETE", 11, "400", "#374151")
    s.text(20, 910, "E next to the terminal -> Hack_Start -> HACK state (BIT-LOCK minigame, guards keep moving)", 11, "400", "#374151")
    # legend
    y = 930
    for i, (k, name) in enumerate([("start", "start / end"), ("proc", "process"), ("io", "input / output"),
                                   ("dec", "decision"), ("loop", "game logic")]):
        s.box(20 + i * 170, y, 30, 22, "", k)
        s.text(58 + i * 170, y + 16, name, 12, "400", "#374151")
    s.h = 965
    return s.render()


def state_machine():
    s = Svg(900, 470)
    def st(x, y, t, kind="proc"):
        return s.box(x, y, 130, 44, t, kind)
    title = st(20, 30, "TITLE\nUI_Title", "start")
    menu = st(220, 30, "MENU\nUI_Menu", "io")
    lsel = st(420, 30, "LEVEL SELECT\nUI_LevelSelect", "io")
    help_ = st(20, 230, "HOW TO PLAY\nUI_Help", "io")
    brief = st(620, 30, "BRIEFING\nUI_Brief", "io")
    play = st(620, 160, "PLAY\nUpdatePlay", "loop")
    pause = st(420, 160, "PAUSE\nUI_Pause", "io")
    hack = st(760, 270, "HACK\nHack_Update", "loop")
    busted = st(420, 270, "BUSTED\nUI_Busted", "dec")
    comp = st(620, 370, "COMPLETE\nUI_Complete", "start")
    name = st(420, 370, "NAME ENTRY\nUI_NameEntry", "io")
    scores = st(220, 370, "HALL OF FAME\nUI_Scores", "io")
    quit_ = st(20, 120, "QUIT\nback to launcher", "start")
    s.arrow([right(title), left(menu)], "ENTER")
    s.arrow([bottom(title), top(quit_)], "ESC")
    s.arrow([right(menu), left(lsel)])
    s.arrow([(240, 74), (240, 252), (150, 252)])
    s.arrow([(220, 60), (190, 60), (190, 135), (150, 135)], "Quit", 160, 100)
    s.arrow([right(lsel), left(brief)], "ENTER")
    s.arrow([(285, 30), (285, 12), (685, 12), (685, 30)], "New / Continue / Random", 380, 9)
    s.arrow([bottom(brief), top(play)], "ENTER")
    s.arrow([(620, 175), (550, 175)], "P / ESC")
    s.arrow([(550, 195), (620, 195)], "resume")
    s.arrow([(750, 182), (825, 182), (825, 270)], "E at terminal", 760, 176)
    s.arrow([(760, 300), (720, 300), (720, 204)], "solved / failed", 726, 250)
    s.arrow([(630, 204), (540, 270)], "caught", 540, 232)
    s.arrow([(550, 282), (650, 204)], "R retry", 600, 262)
    s.arrow([(685, 204), (685, 370)], "exit with diamond", 690, 300)
    s.arrow([left(comp), right(name)], "new record")
    s.arrow([left(name), right(scores)], "ENTER")
    s.arrow([(640, 414), (640, 440), (285, 440), (285, 414)], "no record (last level)", 380, 456)
    s.arrow([top(scores), (330, 74)], "ESC", 336, 330)
    s.arrow([(750, 392), (880, 392), (880, 52), (750, 52)], "next level", 812, 220)
    s.arrow([(420, 300), (300, 300), (300, 74)], "ESC", 352, 296)
    return s.render()
