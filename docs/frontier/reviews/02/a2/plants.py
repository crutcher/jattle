#!/usr/bin/env python3
"""Plants one bug at a time in A2's collector, builds without proofs, and shows which programs go wrong: the root
programs collecting before every move, and B1's driver, which collects before every move too. Beside each bug, the
collector passes over a handle whose cell is gone, so that a program goes wrong only by what it reads itself.
`python3 docs/frontier/reviews/02/a2/plants.py [NAME]` from the repository's root, on a clean tree."""
import concurrent.futures
import pathlib
import subprocess
import sys

import measure

EVAL = "crates/verne/eval/src/eval_ir.rt"
STORE = "crates/verne/eval/src/store.rt"
DRIVER = "docs/frontier/reviews/02/b1/driver"
FRAME = "    reach_held(&fr.slots, todo) + reach_held(&fr.values, todo)\n"
CALLERS = "        looked += reach_frame(&c.frame, &mut todo);\n"
BACK = "                match deliver(dest, v, &mut s.m) {"
ENDED = "    let r = s_run(room(), ci, &prog, &mut s);\n"
STRICT = "None => lost(*h),"
PLANTS = {
    "no bug, no program is expected": [],
    "the callers' frames left out": [(EVAL, CALLERS, "")],
    "the callers' slots left out": [(EVAL, CALLERS, "        looked += reach_held(&c.frame.values, &mut todo);\n")],
    "the callers' statement values left out": [(EVAL, CALLERS, "        looked += reach_held(&c.frame.slots, &mut todo);\n")],
    "only the caller on top": [(EVAL, "    for c in &s.callers {\n", "    for c in s.callers.last() {\n")],
    "excs left out": [(EVAL, "        reach(v, &mut todo);\n    }\n    looked += reach_frame", "    }\n    looked += reach_frame")],
    "only the newest of excs": [(EVAL, "    for v in &s.m.process.excs {\n", "    for v in s.m.process.excs.last() {\n")],
    "the globals left out": [(EVAL, "            BindingKind::Assigned(v) => reach(v, &mut todo),\n            BindingKind::Constant(v) => reach(v, &mut todo),\n            _ => {}\n        }\n    }\n    for v in &s", "            _ => {}\n        }\n    }\n    for v in &s")],
    "the running frame left out": [(EVAL, "    looked += reach_frame(&s.m.frame, &mut todo);\n", "")],
    "tuples not followed": [(STORE, "        Value::Tuple(_) => todo.push(v),\n", "")],
    "immutable instances not followed": [(STORE, "        Value::Instance(_, _, _) => todo.push(v),\n", "")],
    "cells not followed": [(STORE, "                            for x in &self.cells[i].fields {", "                            for x in self.cells[i].fields.first().filter(|_| false) {")],
    "the handles don't move with the cells": [(STORE, "                    self.handles[to] = self.handles[from];\n", "")],
    "a handle given twice": [(STORE, "        self.handles.truncate(to);\n", "        self.handles.truncate(to);\n        self.next = match self.handles.last() {\n            Some(h) => *h as u64 + 1,\n            None => 0,\n        };\n")],
    "a collection inside a return, before the value is delivered": [(EVAL, BACK, "                collect(s);\n" + BACK)],
    "a collection after the run, before the exception is printed": [(EVAL, ENDED, ENDED + "    collect(&mut s);\n")],
}


def seen_by():
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        programs = sorted((measure.HERE / "roots").glob("*.jl"))
        ran = pool.map(lambda p: measure.run(measure.BUILT, p, "always", 1, seconds=20), programs)
        wrong = [p.name for p, r in zip(programs, ran) if r[0] or r[1] != p.with_suffix(".out").read_bytes()]
    try:
        # A lost cell ends the driver at the case that lost it, so its cases run one at a time when it does.
        ran = subprocess.run([f"bazel-bin/{DRIVER}/handlers_unproved"], capture_output=True, text=True, timeout=30)
        if ran.returncode not in (0, 1):
            for k in range(200):
                one = subprocess.run([f"bazel-bin/{DRIVER}/handlers_unproved", str(k)], capture_output=True, text=True, timeout=30)
                if one.returncode == 3:
                    break
                name = subprocess.run([f"bazel-bin/{DRIVER}/handlers_unproved", str(k), "name"], capture_output=True, text=True).stdout.strip()
                wrong += [] if one.returncode == 0 else [f"`{name}`"]
        else:
            wrong += [f"`{l[6:]}`" for l in ran.stdout.splitlines() if l.startswith("WRONG")]
    except subprocess.TimeoutExpired:
        wrong.append("the driver never ends")
    return list(dict.fromkeys(wrong))


files = {f: pathlib.Path(f).read_text() for f in (EVAL, STORE)}
assert not subprocess.run(["git", "status", "--porcelain", "crates"], capture_output=True, text=True).stdout, "commit first"
missed = 0
try:
    for name, edits in PLANTS.items():
        if len(sys.argv) > 1 and sys.argv[1] not in name:
            continue
        texts = dict(files)
        for f, old, new in edits:
            assert texts[f].count(old) == 1, (name, old, texts[f].count(old))
            texts[f] = texts[f].replace(old, new)
        assert texts[STORE].count(STRICT) == 1
        texts[STORE] = texts[STORE].replace(STRICT, "None => {}")
        for f, t in texts.items():
            if pathlib.Path(f).read_text() != t:
                pathlib.Path(f).write_text(t)
        built = subprocess.run(["nice", "-n", "19", "bazel", "build", f"//{DRIVER}:handlers_unproved", "//crates/verne/cli/verne:verne_unproved"], capture_output=True, text=True)
        if built.returncode:
            print(f"{name}: doesn't build\n" + "\n".join(l for l in built.stderr.splitlines() if "error" in l)[:900], flush=True)
            missed += 1
            continue
        wrong = seen_by()
        missed += (not wrong) != ("no program is expected" in name)
        print(f"{name}: {'; '.join(wrong) or 'NOT SEEN'}", flush=True)
finally:
    for f, t in files.items():
        pathlib.Path(f).write_text(t)
sys.exit(missed)
