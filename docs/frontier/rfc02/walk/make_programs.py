#!/usr/bin/env python3
"""Writes random Julia programs with calls inside calls, recursion, aliased mutable structs, shadowed names, closures,
several statements on a line, and now and then an error. They stay in the part of Julia that Verne runs.

  docs/frontier/rfc02/walk/make_programs.py DIR COUNT SEED
"""
import random
import sys
from pathlib import Path


def program(r):
    out = ["mutable struct Box", "    v", "    w", "end", "struct Pair2", "    a", "    b", "end", "conv(x) = x", "conv(b::Box) = b.v"]
    funs = [("conv", 1)]

    def num(names, d=0):
        k = r.randrange(9)
        if d > 2 or k < 2 or not names:
            return str(r.randrange(-3, 9))
        if k < 5:
            return r.choice(names)
        if k < 7:
            return f"({num(names, d + 1)} {r.choice(['+', '-', '*'])} {num(names, d + 1)}) % 97"
        if k == 7:
            c = f"{num(names, d + 1)} {r.choice(['<', '>', '=='])} {num(names, d + 1)}"
            return f"({c} ? {num(names, d + 1)} : {num(names, d + 1)})"
        f, n = r.choice(funs)
        return f"{f}({', '.join(num(names, d + 1) for _ in range(n))})"

    def body(names, boxes, depth, pad, loops):
        names, boxes = list(names) or ["x"], list(boxes)
        for _ in range(r.randrange(2, 5)):
            k = r.randrange(19)
            if k < 3:
                x = r.choice("pqrs")
                out.append(f"{pad}{x} = {num(names)}")
                names.append(x)
            elif k == 3:
                x, y = r.choice("pq"), r.choice("rs")
                out.append(f"{pad}{x} = {num(names)}; {y} = {num(names)}")
                names += [x, y]
            elif k == 4:
                x = r.choice(["b1", "b2"])
                out.append(f"{pad}{x} = Box({num(names)}, {num(names)})")
                boxes.append(x)
            elif k == 5 and boxes:
                out.append(f"{pad}b3 = {r.choice(boxes)}")
                boxes.append("b3")
            elif k in (6, 7) and boxes:
                b = r.choice(boxes)
                out.append(f"{pad}{b}.{r.choice('vw')} = {r.choice([num(names), f'conv({b})'])}")
            elif k == 8:
                out.append(f"{pad}println({num(names)}, \" \", {num(names)})")
            elif k == 9 and depth < 2:
                out.append(f"{pad}if {num(names)} > {num(names)}")
                body(names, boxes, depth + 1, pad + "    ", loops)
                out.append(f"{pad}elseif {num(names)} == {num(names)}")
                body(names, boxes, depth + 1, pad + "    ", loops)
                out.append(f"{pad}end")
            elif k == 10 and depth < 2 and loops:
                i = r.choice("ijp")
                out.append(f"{pad}for {i} in 1:{r.randrange(1, 4)}")
                body(names + [i], boxes, depth + 1, pad + "    ", False)
                out.append(f"{pad}end")
            elif k == 11 and depth < 2 and loops:
                out.append(f"{pad}let n = 0")
                out.append(f"{pad}    while n < {r.randrange(1, 4)} && true")
                out.append(f"{pad}        n = n + 1")
                body(names + ["n"], boxes, depth + 2, pad + "        ", False)
                out.append(f"{pad}    end")
                out.append(f"{pad}end")
            elif k == 12:
                out.append(f"{pad}h = z -> (t = z + 1; t * 2)")
                out.append(f"{pad}println(h({num(names)}))")
            elif k in (13, 14, 15):
                # What the walker says of a name can be held against what the program prints: any name, seen or not.
                x = r.choice(names * 3 + ["p", "q", "r", "s", "x", "g0"] if r.randrange(6) == 0 else names)
                out.append(f'{pad}println("@", {x})')
            elif k == 16:
                # A value from a block of several lines, and the store after it.
                x = r.choice("pqrs")
                out.append(f"{pad}{x} = let {r.choice('pqz')} = {num(names)}")
                out.append(f"{pad}    {num(names)}")
                out.append(f"{pad}end")
                names.append(x)
            elif k == 17 and depth < 2:
                # An inner function that shadows names of its own.
                a, b = r.choice("xpz"), r.choice("xpq")
                out.append(f"{pad}h = {a} -> begin")
                out.append(f"{pad}    let {b} = {num([a])}")
                out.append(f'{pad}        println("@", {b})')
                out.append(f"{pad}    end")
                out.append(f'{pad}    println("@", {a})')
                out.append(f"{pad}    {a} * 2")
                out.append(f"{pad}end")
                out.append(f"{pad}println(h({num(names)}))")
        return names, boxes

    for f in ["f1", "f2", "f3"][: r.randrange(1, 4)]:
        n = r.randrange(1, 3)
        args = ["x", "y"][:n]
        # Now and then the last argument has a default that calls a function.
        default = f" = {num([])}" if r.randrange(4) == 0 else ""
        out.append(f"function {f}({', '.join(args)}{default})")
        names, boxes = body(args, [], 0, "    ", True)
        if r.randrange(12) == 0:
            out.append("    div(1, x - x)")
        # Some names are set on one branch only, so reading one may throw, as it does in Julia.
        out.append(f"    {num(args + (names if r.randrange(4) == 0 else []))}")
        out.append("end")
        funs.append((f, n))
        if default:
            funs.append((f, n - 1))
    out += ["function down(n)", "    n <= 0 && return 0", "    1 + down(n - 1)", "end", "function poke(b, k)", "    b.v = b.v + k", "    b", "end"]
    for _ in range(r.randrange(2, 5)):
        f, n = r.choice(funs)
        out.append(f"println({f}({', '.join(str(r.randrange(9)) for _ in range(n))}))")
    out += [f"g{r.randrange(3)} = Box({r.randrange(9)}, 1)", "g9 = Box(down(3), poke(Box(1, 2), 5))", "g8 = poke(g9.w, down(2))", "println(g9.w.v, g8 === g9.w)"]
    return "\n".join(out) + "\n"


where, count, seed = Path(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
where.mkdir(parents=True, exist_ok=True)
for i in range(count):
    (where / f"made_{seed}_{i}.jl").write_text(program(random.Random(seed * 100003 + i)))
