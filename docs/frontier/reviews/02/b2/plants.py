#!/usr/bin/env python3
"""Plants one bug at a time in `eval`'s spec (so in both evaluators at once, or in one of them) or in its code, and
says what refuses it: `python3 docs/frontier/reviews/02/b2/plants.py [WORD]` from the repository's root, on a clean tree.

A bug in the spec is refused by a law if an error stands in `lemmas/`. If only contracts of the code fail, the proofs
would accept the same bug in the code: only a program shows it."""
import pathlib
import re
import subprocess
import sys

SPEC = pathlib.Path("crates/verne/eval/specs/EvalIr.antt")
CODE = pathlib.Path("crates/verne/eval/src/eval_ir.rt")
CATCH = "handling h (rest (handlers m)) v m)"
PLANTS = {
    "spec: the depth limit is caught": (SPEC, "catchable stack_overflow = false\n", "catchable stack_overflow = true\n"),
    "spec: running out of fuel is caught": (SPEC, "catchable exhausted = false\n", "catchable exhausted = true\n"),
    "spec: a handler stays open when it catches": (SPEC, CATCH, "handling h (handlers m) v m)"),
    "spec: the outermost handler catches": (SPEC, "  (elim (top (handlers m)) [\n", "  (elim (get_elem? (handlers m) 0) [\n"),
    "spec: a catch keeps the newer world": (SPEC, "handling h hs v m = with_world (Handler.world h)", "handling h hs v m = with_world (Machine.world m)"),
    "spec: the value has the handler's world": (SPEC, "elim (reify y (Machine.world m)", "elim (reify y (Handler.world h)"),
    "spec: the caller is restored after the delivery": (SPEC, "cs y (deliver (Suspended.dest c) v (resumed c m)).1\n]", "cs y m\n]"),
    "spec: the recursion doesn't catch": (SPEC, "bind_split step_result (caught (step_with (r f) bs ci i st m))", "bind_split step_result (step_with (r f) bs ci i st m)"),
    "spec: the machine's callers don't catch": (SPEC, "unwind y (c ∷ cs) m = under c (unwind y cs m)", "unwind y (c ∷ cs) m = stopped (finished (thrown y)) m"),
    "spec: a caller that catches has fuel of its own again": (SPEC, "pc = l; fuel = Suspended.fuel c; m = (catch_in", "pc = l; fuel = suc (Suspended.fuel c); m = (catch_in"),
    "spec: rethrow() leaves the exception on the list": (SPEC, "rethrow_m m = elim (top (excs m)) [\n  | some v ↦ (stop (raised v), with_process (with_excs (rest (excs m)) (Machine.process m)) m)", "rethrow_m m = elim (top (excs m)) [\n  | some v ↦ (stop (raised v), m)"),
    "spec: rethrow(e) leaves the old one": (SPEC, "  | some u ↦ (stop (raised v), with_process (with_excs (rest (excs m)) (Machine.process m)) m)", "  | some u ↦ (stop (raised v), m)"),
    "spec: rethrow(e) throws the one being handled": (SPEC, "  | some u ↦ (stop (raised v),", "  | some u ↦ (stop (raised u),"),
    "spec: pop_exception takes one too many": (SPEC, "with_excs (take d (excs m))", "with_excs (take (d - 1) (excs m))"),
    "spec: leave closes one more": (SPEC, "take (length (handlers m) - n) (handlers m)", "take (length (handlers m) - suc n) (handlers m)"),
    "spec: a DivideError has another type": (SPEC, "exc_instance builtins-DIVIDEERROR", "exc_instance builtins-METHODERROR"),
    "spec: a MethodError loses its arguments": (SPEC, "(f ∷ tuple (of_list vs) ∷ int w ∷ [])", "(f ∷ tuple (of_list []) ∷ int w ∷ [])"),
    "code: the depth limit is caught": (CODE, "        Exception::StackOverflowError => false,\n        _ => true,", "        _ => true,"),
    "code: a handler stays open when it catches": (CODE, "            m.frame.handlers.truncate(n - 1);\n", ""),
    "code: the caller is restored after the delivery": (CODE, "                s.m.frame = frame;\n                s.m.world = world;\n                // The caller runs", "                // The caller runs"),
    "code: the recursion doesn't catch": (CODE, "                Caught::At(l) => i = l,\n", "                Caught::At(_) => return Run::Finished(Outcome::Thrown(Exception::Unsupported)),\n"),
}


def owner(path, line):
    lines = pathlib.Path(path).read_text().splitlines()[:line]
    names = [m.group(1) for m in map(re.compile(r"(?:abbrev )?(?:pub )?([^\s:]+) (?:\{[^}]*\} )?: ").match, lines) if m]
    return names[-1] if names else "?"


for name, (path, old, new) in PLANTS.items():
    if len(sys.argv) > 1 and sys.argv[1] not in name:
        continue
    clean = path.read_text()
    assert clean.count(old) == 1, (name, clean.count(old))
    try:
        path.write_text(clean.replace(old, new))
        ran = subprocess.run(["bazel", "run", "//crates/verne/eval:eval.dev"], capture_output=True, text=True)
        out = re.sub(r"\x1b\[[0-9;]*m", "", ran.stdout + ran.stderr)
        laws = [f"{pathlib.Path(p).stem}.{owner(p, int(n))}" for p, n in re.findall(r"^error[^\n]*\n\s+--> (crates/verne/eval/lemmas/\S+?):(\d+)", out, re.M)]
        code = re.findall(r"^error: `eval_ir-(\S+)` has goals", out, re.M)
        other = len(re.findall(r"^error", out, re.M)) - len(laws) - len(code)
        verdict = "refused by " + ", ".join(dict.fromkeys(laws)) if laws else "contracts of the code only" if code or other else "NOT SEEN"
        print(f"{name}: {verdict}" + (f" [{', '.join(code)}]" if code else "") + (f" (+{other})" if other else ""), flush=True)
    finally:
        path.write_text(clean)
