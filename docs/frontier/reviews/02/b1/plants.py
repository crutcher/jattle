#!/usr/bin/env python3
"""Plants one bug at a time in the spike's handlers, builds the driver without proofs, and shows which cases
go wrong: `python3 docs/frontier/reviews/02/b1/plants.py` from the repository's root, on a clean tree."""
import pathlib
import subprocess

FILE = pathlib.Path("crates/verne/eval/src/eval_ir.rt")
TARGET = "docs/frontier/reviews/02/b1/driver"
RESTORE = "                s.code = code;\n                s.pc = pc;\n                s.fuel = fuel;\n                match deliver(dest, v, &mut s.m) {\n                    Stepped::Done(_) => None,"
PLANTS = {
    "the machine delivers before the caller runs again": (RESTORE,
        "                match deliver(dest, v, &mut s.m) {\n                    Stepped::Done(_) => {\n                        s.code = code;\n                        s.pc = pc;\n                        s.fuel = fuel;\n                        None\n                    }"),
    "the depth limit is caught": ("        Exception::StackOverflowError => false,\n        _ => true,", "        _ => true,"),
    "running out of fuel is caught": ("        Exception::Exhausted => false,\n", ""),
    "a catch keeps the newer world": ("            m.world = h.world;\n", ""),
    "a handler stays open when it catches": ("            m.process.excs.push(v);\n",
        "            m.process.excs.push(v);\n            m.frame.handlers.push(Handler { target: h.target, world: h.world });\n"),
    "rethrow leaves the exception on the stack": ("        Some(v) => Exception::Raised(v),\n        None => Exception::ErrorException(b\"rethrow() not",
        "        Some(v) => {\n            m.process.excs.push(v.clone());\n            Exception::Raised(v)\n        }\n        None => Exception::ErrorException(b\"rethrow() not"),
    "the recursion doesn't catch": ("            Stepped::Fail(e) => match catch_in(e, m) {",
        "            Stepped::Fail(e) => match Err::<usize, Exception>(e) {"),
    "the machine's catching caller keeps the callee's fuel": ("                s.code = code;\n                s.fuel = fuel;\n                s.m.frame",
        "                s.code = code;\n                let _lost = fuel;\n                s.m.frame"),
}

clean = FILE.read_text()
try:
    for name, (old, new) in PLANTS.items():
        assert clean.count(old) == 1, name
        FILE.write_text(clean.replace(old, new))
        built = subprocess.run(["bazel", "build", f"//{TARGET}:handlers_unproved"], capture_output=True, text=True)
        if built.returncode:
            print(f"{name}: doesn't build\n{built.stderr[-600:]}")
            continue
        try:
            ran = subprocess.run([f"bazel-bin/{TARGET}/handlers_unproved"], capture_output=True, text=True, timeout=15)
            wrong = [line[6:] for line in ran.stdout.splitlines() if line.startswith("WRONG")]
            print(f"{name}: {'NOT SEEN' if ran.returncode == 0 else '; '.join(wrong) or f'exit {ran.returncode}'}")
        except subprocess.TimeoutExpired:
            print(f"{name}: never ends")
finally:
    FILE.write_text(clean)
