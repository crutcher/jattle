#!/usr/bin/env python3
"""Moves in an iteration of `loop.jl`'s loop, from the fuel: a move spends one unit (`move_one`), and the `cli`
profile gives an activation 10^6. So the longest loop that one activation can finish gives the moves an iteration.

    python3 docs/frontier/reviews/02/a1/moves.py BINARY"""
import pathlib
import subprocess
import sys
import tempfile

FUEL = 1_000_000
LOOP = """function sum_to(n)
    i = 0
    s = 0
    while i < n
        s = s + i
        i = i + 1
    end
    s
end
println(sum_to({}))
"""
CALLS = """function one(k)
    k + 1
end
function main(n)
    k = 0
    t = 0
    while k < n
        t = t + one(20000)
        k = k + 1
    end
    t
end
println(main({}))
"""


def finishes(binary, folder, program, n, flags):
    path = folder / "m.jl"
    path.write_text(program.format(n))
    r = subprocess.run([binary, *flags, path], capture_output=True)
    if r.returncode == 0:
        return True
    assert b"verne ran out of fuel" in r.stderr, r.stderr
    return False


def longest(binary, folder, program, flags):
    lo, hi = 1, FUEL
    while hi - lo > 1:
        mid = (lo + hi) // 2
        lo, hi = (mid, hi) if finishes(binary, folder, program, mid, flags) else (lo, mid)
    return lo


with tempfile.TemporaryDirectory() as folder:
    folder = pathlib.Path(folder)
    for flags in (["--machine"], []):
        name = flags[0] if flags else "recursion"
        n = longest(sys.argv[1], folder, LOOP, flags)
        m = longest(sys.argv[1], folder, CALLS, flags)
        print(f"{name}: sum_to({n}) finishes and sum_to({n + 1}) runs out, so {FUEL / n:.4f} moves an iteration; "
              f"main's loop of one call a turn: main({m}), so {FUEL / m:.4f} moves a turn")
