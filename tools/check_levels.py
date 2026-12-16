"""Validate NIGHT VAULT level files (development helper).

Checks every levels/levelN.txt:
  * 20 map rows of exactly 40 characters, closed outer wall
  * one start '@', one diamond 'D', at least one exit 'E'
  * a heist is possible: collect keys -> open doors -> hack terminal ->
    vault doors open -> diamond -> exit (simulated with repeated BFS)
  * every guard patrol point is reachable from the guard start WITHOUT
    passing locked doors or the vault door (guards cannot open them)
  * cameras sit on walkable tiles
Usage:  python tools/check_levels.py [files...]
"""
import sys, glob, os
from collections import deque

W, H = 40, 20
SOLID = set("#kpsRBYVTC")           # tiles a person cannot walk on
DOORS = {"R": "r", "B": "b", "Y": "y"}


def load(path):
    lines = open(path, encoding="ascii").read().split("\n")
    grid = [l.rstrip("\r") for l in lines[:H]]
    meta = [l.rstrip("\r") for l in lines[H:] if l.strip()]
    return grid, meta


def bfs(grid, start, passable):
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in seen and passable(grid[ny][nx]):
                seen.add((nx, ny))
                q.append((nx, ny))
    return seen


def check(path):
    errs = []
    grid, meta = load(path)
    for i, row in enumerate(grid):
        if len(row) != W:
            errs.append(f"row {i} has {len(row)} chars")
    if errs:
        return errs
    for x in range(W):
        if grid[0][x] != "#" or grid[H - 1][x] != "#":
            errs.append(f"outer wall open at column {x}")
    for y in range(H):
        if grid[y][0] != "#" or grid[y][W - 1] != "#":
            errs.append(f"outer wall open at row {y}")
    find = lambda c: [(x, y) for y in range(H) for x in range(W) if grid[y][x] == c]
    starts, dias, exits = find("@"), find("D"), find("E")
    if len(starts) != 1: errs.append("need exactly one '@'")
    if len(dias) != 1: errs.append("need exactly one 'D'")
    if not exits: errs.append("need an exit 'E'")
    if errs:
        return errs

    # ---- simulate the heist ----
    keys, vault_open = set(), False
    while True:
        def ok(c):
            if c in DOORS:
                return DOORS[c] in keys
            if c == "V":
                return vault_open
            return c not in SOLID
        reach = bfs(grid, starts[0], ok)
        new_keys = {grid[y][x] for (x, y) in reach if grid[y][x] in "rby"} - keys
        term = any(grid[y][x] == "T" for (x, y) in
                   [(a + dx, b + dy) for (a, b) in reach for dx, dy in ((1,0),(-1,0),(0,1),(0,-1))])
        changed = bool(new_keys) or (term and not vault_open)
        keys |= new_keys
        vault_open = vault_open or term
        if not changed:
            break
    if dias[0] not in reach: errs.append("diamond not reachable")
    if not any(e in reach for e in exits): errs.append("exit not reachable")
    if not vault_open and "V" in "".join(grid): errs.append("terminal not reachable")

    # ---- guards / cameras ----
    guard_ok = lambda c: c not in SOLID
    names = 0
    for line in meta:
        word = line.split()[0]
        if word == "NAME": names += 1
        if word == "GUARD":
            pts = [tuple(map(int, p.split(","))) for p in line.split()[1:]]
            g0 = pts[0]
            if grid[g0[1]][g0[0]] in SOLID:
                errs.append(f"guard start {g0} is solid")
                continue
            area = bfs(grid, g0, guard_ok)
            for p in pts[1:]:
                if p not in area:
                    errs.append(f"guard {g0}: waypoint {p} unreachable")
            if abs(g0[0] - starts[0][0]) + abs(g0[1] - starts[0][1]) < 8:
                errs.append(f"guard {g0} starts too close to the player")
        if word == "CAM":
            _, x, y, a = line.split()
            if grid[int(y)][int(x)] in SOLID:
                errs.append(f"camera {x},{y} on a solid tile")
    if names != 1: errs.append("need one NAME line")
    return errs


if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..")
    files = sys.argv[1:] or sorted(glob.glob(os.path.join(root, "levels", "level*.txt")))
    bad = 0
    for f in files:
        e = check(f)
        print(("OK   " if not e else "FAIL ") + os.path.basename(f))
        for msg in e:
            print("     -", msg)
        bad += bool(e)
    sys.exit(1 if bad else 0)
