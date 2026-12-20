#!/usr/bin/env python3
"""Differential testing of a crate against Julia: generated operations go through the crate's driver
and through Julia, and the results must agree.

    tools/difftest.py nat                       the regressions, then 1000 generated cases, seed 1
    tools/difftest.py nat --fuzz 20000 --seed 7
    tools/difftest.py nat --only mul            only some operations
    tools/difftest.py nat --save                keep each shrunk failure as a regression

Each crate has a driver (a Rattle binary that reads `op a b ...` lines with operands in hex), and an
operation table for Julia, `tools/difftest/CRATE.jl`. The regressions in tests/difftest/CRATE/regressions.txt
run every time. A failure is shrunk to a smaller case that still fails, and printed with its seed.
"""

import argparse
import os
import pathlib
import random
import subprocess
import sys
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
JULIA = os.environ.get("JULIA", "julia")

W = 1 << 64


# ---- Operands

def gen_nat(rng):
    """A natural, biased to the edges of limbs."""
    kind = rng.random()
    if kind < 0.1:
        return rng.choice([0, 1, 2, W - 1, W, W + 1, W * W - 1, W * W])
    if kind < 0.2:
        k = rng.randint(1, 6)
        return rng.choice([W ** k - 1, W ** k, W ** k + 1, 1 << rng.randint(0, 64 * k)])
    k = rng.choice([1, 1, 2, 2, 3, 4, 5, 8, rng.randint(1, 40)])
    n = 0
    for _ in range(k):
        n = n * W + rng.choice([0, 1, W - 1, 1 << 63, rng.getrandbits(64), rng.getrandbits(64), rng.getrandbits(64)])
    return n


def gen_word(rng):
    return rng.choice([0, 1, 2, 10, W - 1, 1 << 63, rng.getrandbits(64), rng.getrandbits(rng.randint(1, 64))])


def gen_shift(rng):
    """A shift or bit index: near the edges of limbs, or small."""
    if rng.random() < 0.5:
        return max(0, 64 * rng.randint(0, 5) + rng.choice([-1, 0, 1]))
    return rng.randint(0, 400)


GENERATORS = {"nat": gen_nat, "word": gen_word, "shift": gen_shift}


def shrinks(n, kind):
    """Smaller operands to try in place of `n`: fewer limbs first, then limbs zeroed or made 1, then fewer bits."""
    out = [0, 1]
    k = (n.bit_length() + 63) // 64
    limbs = [(n >> (64 * i)) % W for i in range(k)]
    if k > 1:
        out.append(n % W ** (k - 1))  # drop the top limb
        out.append(n >> 64)  # drop the bottom limb
    for i, limb in enumerate(limbs):
        if limb > 1:
            out.append(n - (limb - 1) * W ** i)  # this limb to 1
        if limb:
            out.append(n - limb * W ** i)  # this limb to 0
    if k <= 2:
        out += [n >> 1, n >> 8, n & (n - 1) if n else 0]  # fewer bits, or the lowest set bit cleared
    return [m for m in dict.fromkeys(out) if 0 <= m < n]


def size(case):
    return (sum(a.bit_length() for a in case[1]), case[1])


# ---- Crates

CRATES = {
    "nat": {
        "driver": "//crates/nat/driver:nat_driver_unproved",
        "binary": "bazel-bin/crates/nat/driver/nat_driver_unproved",
        "ops": {
            "add": ["nat", "nat"],
            "sub": ["nat", "nat"],
            "mul": ["nat", "nat"],
            "mulsmall": ["nat", "word", "word"],
            "lt": ["nat", "nat"],
            "eq": ["nat", "nat"],
            "and": ["nat", "nat"],
            "or": ["nat", "nat"],
            "xor": ["nat", "nat"],
            "andnot": ["nat", "nat"],
            "bitlen": ["nat"],
            "tz": ["nat"],
            "testbit": ["nat", "shift"],
            "shl": ["nat", "shift"],
            "lowbits": ["nat", "shift"],
            "setbit": ["nat", "shift"],
            "shr": ["nat", "shift"],
            "divsmall": ["nat", "word"],
            "remsmall": ["nat", "word"],
        },
        # Cases worth more than their share: operands that are equal, or one apart.
        "tweak": lambda rng, op, args: [args[0]] * 2 if op in ("sub", "lt", "eq", "and", "or", "xor", "andnot") and rng.random() < 0.2 else args,
    },
}


def line(op, args):
    return " ".join([op] + [format(a, "x") for a in args])


def run_driver(crate, lines):
    binary = ROOT / CRATES[crate]["binary"]
    done = subprocess.run([str(binary)], input="\n".join(lines) + "\n", capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit(f"error: the driver exited with {done.returncode}: {done.stderr[-2000:]}")
    return done.stdout.splitlines()


ORACLES = {}


def run_julia(crate, lines):
    """Julia's answers, from one process per crate that serves the whole run."""
    if crate not in ORACLES:
        oracle = ROOT / "tools/difftest/oracle.jl"
        table = ROOT / f"tools/difftest/{crate}.jl"
        ORACLES[crate] = subprocess.Popen([JULIA, "--startup-file=no", str(oracle), str(table)],
                                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    julia = ORACLES[crate]

    def feed():
        julia.stdin.write("\n".join(lines + ["end"]) + "\n")
        julia.stdin.flush()

    # Written from another thread, so that a large batch can't fill both pipes at once.
    writer = threading.Thread(target=feed)
    writer.start()
    out = []
    while True:
        answer = julia.stdout.readline()
        if not answer:
            sys.exit("error: julia stopped before it answered")
        answer = answer.rstrip("\n")
        if answer == "end":
            writer.join()
            return out
        out.append(answer)


def compare(crate, cases):
    """The cases on which the driver and Julia disagree, with both answers."""
    lines = [line(op, args) for op, args in cases]
    got, want = run_driver(crate, lines), run_julia(crate, lines)
    if len(got) != len(lines) or len(want) != len(lines):
        sys.exit(f"error: {len(lines)} cases gave {len(got)} answers from the driver and {len(want)} from Julia")
    return [(case, g, w) for case, g, w in zip(cases, got, want) if g != w]


def shrink(crate, case):
    """A smaller case that still fails, found greedily."""
    op, args = case
    kinds = CRATES[crate]["ops"][op]
    for _ in range(500):
        tries = []
        for i, (a, kind) in enumerate(zip(args, kinds)):
            for smaller in shrinks(a, kind):
                tries.append((op, args[:i] + [smaller] + args[i + 1:]))
        if not tries:
            return (op, args)
        failing = compare(crate, tries)
        if not failing:
            return (op, args)
        op, args = min((f[0] for f in failing), key=size)
    return (op, args)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("crate", choices=sorted(CRATES))
    ap.add_argument("--fuzz", type=int, default=1000, help="how many cases to generate")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--only", nargs="*", help="only these operations")
    ap.add_argument("--save", action="store_true", help="keep shrunk failures as regressions")
    ap.add_argument("--no-build", action="store_true", help="use the driver as it was last built")
    args = ap.parse_args()
    spec = CRATES[args.crate]

    if not args.no_build:
        built = subprocess.run(["bazel", "build", spec["driver"]], cwd=ROOT, capture_output=True, text=True)
        if built.returncode != 0:
            sys.exit(f"error: building {spec['driver']} failed:\n{built.stderr[-3000:]}")

    regressions = ROOT / f"tests/difftest/{args.crate}/regressions.txt"
    old = []
    if regressions.exists():
        for text in regressions.read_text().splitlines():
            words = text.split("#", 1)[0].split()
            if words:
                old.append((words[0], [int(w, 16) for w in words[1:]]))

    rng = random.Random(args.seed)
    ops = args.only or sorted(spec["ops"])
    new = []
    for _ in range(args.fuzz):
        op = rng.choice(ops)
        operands = [GENERATORS[kind](rng) for kind in spec["ops"][op]]
        new.append((op, spec.get("tweak", lambda r, o, a: a)(rng, op, operands)))

    failures = compare(args.crate, old + new)
    print(f"{args.crate}: {len(old)} regressions and {len(new)} generated cases (seed {args.seed}): "
          f"{len(old) + len(new) - len(failures)} agree, {len(failures)} differ")
    if not failures:
        return 0
    seen = set()
    for (case, got, want) in failures[:5]:
        small = shrink(args.crate, case)
        text = line(*small)
        if text in seen:
            continue
        seen.add(text)
        g, w = compare(args.crate, [small])[0][1:]
        print(f"  {text}\n    driver: {g}\n    julia:  {w}")
        if args.save:
            regressions.parent.mkdir(parents=True, exist_ok=True)
            with regressions.open("a") as f:
                f.write(f"{text}  # seed {args.seed}\n")
    return 1


if __name__ == "__main__":
    sys.exit(main())
