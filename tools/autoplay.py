"""Build an NV_KEYS input script that plays a level automatically (dev test).

    python tools/autoplay.py <level> x,y x,y HACK x,y ...  -> prints NV_KEYS

Each x,y is a tile to walk to (BFS on the level file, doors are passable;
the first time a locked door is entered one extra frame is added because
bumping into the door opens it instead of moving).  HACK presses E at the
terminal and F9 (debug auto-solve) and waits for the vault to open.
The player walks at 2 px per frame = 8 frames per tile.
"""
import sys, os
from collections import deque

W, H = 40, 20
SOLID = set("#kpsTC")
SC = {"R": 79, "L": 80, "D": 81, "U": 82, "E": 8, "F9": 66}
DIRS = {(1, 0): "R", (-1, 0): "L", (0, 1): "D", (0, -1): "U"}


def bfs(grid, a, b):
    prev = {a: None}
    q = deque([a])
    while q:
        c = q.popleft()
        if c == b:
            break
        for d in DIRS:
            n = (c[0] + d[0], c[1] + d[1])
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in prev and grid[n[1]][n[0]] not in SOLID:
                prev[n] = c
                q.append(n)
    if b not in prev:
        raise SystemExit(f"no path {a} -> {b}")
    path, c = [], b
    while c != a:
        path.append(c)
        c = prev[c]
    return path[::-1]


def main():
    root = os.path.join(os.path.dirname(__file__), "..")
    grid = open(os.path.join(root, "levels", f"level{sys.argv[1]}.txt")).read().split("\n")[:H]
    pos = next((x, y) for y in range(H) for x in range(W) if grid[y][x] == "@")
    frame, out, opened = 2, [], set()
    for goal in sys.argv[2:]:
        if goal == "HACK":
            out.append(f"{frame}:{SC['E']}:1")
            out.append(f"{frame + 10}:{SC['F9']}:1")
            frame += 80
            continue
        if goal.startswith("WAIT"):
            frame += int(goal[4:])
            continue
        tgt = tuple(map(int, goal.split(",")))
        path = bfs(grid, pos, tgt)
        runs, cur = [], pos
        for step in path:
            d = DIRS[(step[0] - cur[0], step[1] - cur[1])]
            extra = 1 if grid[step[1]][step[0]] in "RBY" and step not in opened else 0
            opened.add(step)
            if runs and runs[-1][0] == d:
                runs[-1][1] += 8 + extra
            else:
                runs.append([d, 8 + extra])
            cur = step
        for d, n in runs:
            out.append(f"{frame}:{SC[d]}:{n}")
            frame += n + 2          # small pause between moves
        pos = tgt
    print(",".join(out))
    print(f"# total frames {frame}", file=sys.stderr)


main()
