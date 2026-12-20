#!/usr/bin/env python3
"""Checks that the green trees Julia's parser gives are well formed by the spec (specs/Tree.antt).

Run tools/spec_check.sh first: this uses the project that it sets up under build/specdev. Each
`.green` file of the parse corpus is read back into postorder nodes and `well_formed` is evaluated
by antt, with the length of its source. A node's head doesn't take part, so each gets `Block`.

  spec_tree.py [FILE.green...]       the whole parse corpus if no file is given
"""
import glob, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = ROOT + "/build/specdev"
ANTT = os.environ.get("RATTLE", ROOT + "/../rattle") + "/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt"

def postorder(path):
    """The nodes of a .green file in postorder, as (leaf, span, descendants)."""
    lines = [l for l in open(path, encoding="utf-8").read().split("\n") if l]
    out, i = [], 0
    def node():
        nonlocal i
        fields = lines[i].strip(" ").split("\t")
        i += 1
        if len(fields) == 2:
            out.append((True, int(fields[1]), 0))
            return
        start = len(out)
        for _ in range(int(fields[2])):
            node()
        out.append((False, int(fields[1]), len(out) - start))
    node()
    assert i == len(lines), path
    return out

def term(nodes):
    items = ", ".join(f"n {'true' if leaf else 'false'} {span} {descendants}" for leaf, span, descendants in nodes)
    return f"[ {items} ]"

def main(paths):
    lines = ["from Rattle.syntax.specs.Tree use well_formed", "from Rattle.syntax.types use Block, tree-Node as Node", "from Rattle.lexer.types use EndMarker",
             "from Prim.Native.Nat use ℕ", "from std.Bool use Bool, false, true", "from std.List use List, [], ◌∷◌", "",
             "n : Bool → ℕ → ℕ → Node",
             "n leaf span descendants = record { head = Block; flags = 0; span = span; descendants = descendants; leaf = leaf; orig = EndMarker }", ""]
    for k, path in enumerate(paths):
        size = os.path.getsize(path[:-len(".green")] + ".jl")
        lines += [f"t{k} : Bool", f"t{k} = well_formed {term(postorder(path))} {size}", ""]
    open(f"{S}/src/Try.antt", "w").write("\n".join(lines))
    env = dict(os.environ, ANTT_CACHE_DIR=f"{S}/cache")
    bad = 0
    for k, path in enumerate(paths):
        out = subprocess.run([ANTT, "nf", "src/Try.antt", f"t{k}"], cwd=S, env=env, capture_output=True, text=True)
        if out.returncode != 0:
            sys.exit(out.stdout + out.stderr)
        if not re.search(r"\btrue\b", out.stdout):
            bad += 1
            print("NOT WELL FORMED:", path, out.stdout.strip()[-200:])
    print(f"{len(paths) - bad} of {len(paths)} trees are well formed")
    return bad

if __name__ == "__main__":
    paths = sys.argv[1:] or sorted(glob.glob(ROOT + "/tests/conformance/parse/**/*.green", recursive=True))
    sys.exit(1 if main(paths) else 0)
