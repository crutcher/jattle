#!/usr/bin/env python3
"""Spike 1's dummy field: add `pad : ℕ` to `Process`, spec and code, everywhere a `Process` is built.

Run from the repository root. Edits in place; `git diff --stat` afterwards is the measurement.
Every edit is a literal replacement that must match exactly once, so a moved line fails loudly.
"""
import pathlib, sys

V = pathlib.Path("crates/verne")
EDITS = [
    (V / "eval/specs/Process.antt", [
        ("  pub bodies : Option (List CodeInfo)\n",
         "  pub bodies : Option (List CodeInfo)\n  -- Spike (RFC 03 review): a field with no meaning.\n  pub pad : ℕ\n"),
        ("start = record { globals = []; trace = []; defs = start_defs; bodies = none }",
         "start = record { globals = []; trace = []; defs = start_defs; bodies = none; pad = 0 }"),
        ("set_defs d p = record { globals = Process.globals p; trace = Process.trace p; defs = d; bodies = Process.bodies p }",
         "set_defs d p = record { globals = Process.globals p; trace = Process.trace p; defs = d; bodies = Process.bodies p; pad = Process.pad p }"),
        ("set_globals gs p = record { globals = gs; trace = Process.trace p; defs = Process.defs p; bodies = Process.bodies p }",
         "set_globals gs p = record { globals = gs; trace = Process.trace p; defs = Process.defs p; bodies = Process.bodies p; pad = Process.pad p }"),
        ("emit e p = record { globals = Process.globals p; trace = Process.trace p ++ (e ∷ []); defs = Process.defs p; bodies = Process.bodies p }",
         "emit e p = record { globals = Process.globals p; trace = Process.trace p ++ (e ∷ []); defs = Process.defs p; bodies = Process.bodies p; pad = Process.pad p }"),
        ("emit_all es p = record { globals = Process.globals p; trace = Process.trace p ++ es; defs = Process.defs p; bodies = Process.bodies p }",
         "emit_all es p = record { globals = Process.globals p; trace = Process.trace p ++ es; defs = Process.defs p; bodies = Process.bodies p; pad = Process.pad p }"),
        ("with_bodies bs p = record { globals = Process.globals p; trace = Process.trace p; defs = Process.defs p; bodies = bs }",
         "with_bodies bs p = record { globals = Process.globals p; trace = Process.trace p; defs = Process.defs p; bodies = bs; pad = Process.pad p }"),
    ]),
    (V / "eval/src/process.rt", [
        ("    pub bodies: Option<Vec<CodeInfo>>,\n}",
         "    pub bodies: Option<Vec<CodeInfo>>,\n    /// Spike (RFC 03 review): a field with no meaning.\n    pub pad: u64,\n}"),
        ("ghost Process = { λ globals trace defs bodies. record { globals = globals; trace = trace; defs = defs; bodies = bodies } };",
         "ghost Process = { λ globals trace defs bodies pad. record { globals = globals; trace = trace; defs = defs; bodies = bodies; pad = pad } };"),
        ("Process { globals: Vec::new(), trace: Vec::new(), defs: start_defs(), bodies: None }",
         "Process { globals: Vec::new(), trace: Vec::new(), defs: start_defs(), bodies: None, pad: 0 }"),
    ]),
    (V / "eval/src/eval_ir.rt", [
        ("        bodies: None,\n    }\n}",
         "        bodies: None,\n        pad: 0,\n    }\n}"),
    ]),
]

for path, pairs in EDITS:
    text = path.read_text()
    for old, new in pairs:
        n = text.count(old)
        if n != 1:
            sys.exit(f"{path}: {n} matches for {old[:60]!r}")
        text = text.replace(old, new)
    path.write_text(text)
print("applied")
