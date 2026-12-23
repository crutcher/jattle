#!/usr/bin/env python3
"""Spike 1, variant (b): `Process`'s setters written with AnTT's record update syntax,
`record p { f = x }`, so that a new field touches none of them. Run from the repository root.
With `--field`, then add the field with no meaning (record, `start`, code) without touching setters.
"""
import pathlib, sys

P = pathlib.Path("crates/verne/eval/specs/Process.antt")
SETTERS = [
    ("set_defs d p = record { globals = Process.globals p; trace = Process.trace p; defs = d; bodies = Process.bodies p }",
     "set_defs d p = record p { defs = d }"),
    ("set_globals gs p = record { globals = gs; trace = Process.trace p; defs = Process.defs p; bodies = Process.bodies p }",
     "set_globals gs p = record p { globals = gs }"),
    ("emit e p = record { globals = Process.globals p; trace = Process.trace p ++ (e ∷ []); defs = Process.defs p; bodies = Process.bodies p }",
     "emit e p = record p { trace = Process.trace p ++ (e ∷ []) }"),
    ("emit_all es p = record { globals = Process.globals p; trace = Process.trace p ++ es; defs = Process.defs p; bodies = Process.bodies p }",
     "emit_all es p = record p { trace = Process.trace p ++ es }"),
    ("with_bodies bs p = record { globals = Process.globals p; trace = Process.trace p; defs = Process.defs p; bodies = bs }",
     "with_bodies bs p = record p { bodies = bs }"),
]

def apply(path, pairs):
    text = path.read_text()
    for old, new in pairs:
        if text.count(old) != 1:
            sys.exit(f"{path}: {text.count(old)} matches for {old[:60]!r}")
        text = text.replace(old, new)
    path.write_text(text)

if "--field" in sys.argv:
    # The field with no meaning, as dummy_field.py adds it, but for the setters.
    sys.path.insert(0, str(pathlib.Path(__file__).parent))
    src = (pathlib.Path(__file__).parent / "dummy_field.py").read_text()
    edits = {}
    exec(src.split("for path, pairs in EDITS:")[0], edits)
    for path, pairs in edits["EDITS"]:
        apply(path, [(o, n) for o, n in pairs if not o.startswith(("set_", "emit", "with_bodies"))])
    print("field added")
else:
    apply(P, SETTERS)
    print("setters rewritten")
