#!/usr/bin/env python3
"""Lines of spec and proof, as AnTT's formatter breaks them (100 columns). Blank lines, imports and lines that are only a comment don't count."""
import os, re
os.chdir(os.path.dirname(os.path.abspath(__file__)))

def lines(path):
    out, header = [], False
    for line in open(path):
        if re.match(r"(pub )?(from|use|mod) |pub mod ", line) and not line.startswith("mod _"):
            header = True
            continue
        if header and re.match(r" {4}\S", line):
            continue
        header = False
        if line.strip() and not line.strip().startswith(("--", "//")):
            out.append(line.rstrip())
    return out

def block(text, start, stop):
    """The lines from the first that matches `start` to before the next that matches `stop`."""
    i = next(k for k, line in enumerate(text) if re.search(start, line))
    j = next((k for k in range(i + 1, len(text)) if re.search(stop, text[k])), len(text))
    return j - i

specs, base, model = lines("specs/Lib.antt"), lines("specs/Base.antt"), lines("specs/Model.antt")
inv, lib = lines("proofs/Invariants.antt"), lines("proofs/Lib.antt")
turn, once_, lanes, loads, tie = (lines(f"proofs/{n}.antt") for n in ("Turn", "Once", "Lanes", "Loads", "Tie"))
code = {"macro": lines("src/lib.rt"), "once": lines("src/once.rt")}

filled = block(base, r"record Filled", r"^(?!  )")
going = block(inv, r"Going :", r"^abbrev pub step")
blind = block(lanes, r"^pub times", r"^pub plus")
splits = block(lib, r"^bits :", r"^some_word")
print("ONCE, for every instruction")
print(f"  what a loop promises (specs/Base, `float`, `word`)    {len(base) - filled + 6:4}")
print(f"  the loop: one turn, and its invariant                 {len(turn) + going:4}")
print(f"  loads and casts of eight lanes                        {len(loads):4}")
print(f"  vectors as lists of lanes                             {len(lanes) - 2 * blind:4}  and {blind} for each float operation (`times`, `plus`)")
body = block(lib, r"^pub once-each-loop", r"^finish")
print(f"  the loop as one function, in place of `turn`          {len(once_) + filled + body + block(inv, r'once-each .*:', 'zzz') + block(lib, r'^finish', r'^pub once-step'):4}")
print(f"  the model of a lane, and what `AtOnce` says (specs)   {len(model):4}")
print(f"  from the promise to `Together` (proofs/Tie)           {len(tie) + splits + block(lib, r'^pub step_at_once', r'^pub once-each'):4}")

loops = dict(Mul="each!loop-q", Add="each!loop-q-in-Add", MulAdd="each!loop-q-in-MulAdd", MulAddK="each!loop-q-in-MulAddK", AddI="each_u!loop-q", XorShrMul="each_u!loop-q-in-XorShrMul")
print("\nEACH INSTRUCTION      code  spec  model |  as in the engine: invariant  answer   total |  as one function: answer   total")
for op, loop in loops.items():
    arm = [block(code[form], rf"Op::{op} =>", r"^        Op::|^    }") for form in ("macro", "once")]
    spec, some = block(specs, rf"^lane_of {op} ", r"^\S"), block(lib, rf"^some_word {op} ", r"^\S")
    invariant = block(inv, rf"^  {re.escape(loop)} =", rf"^  {re.escape(loop)}-measure") + 1
    answer = block(lib, rf"^pub step-{re.escape(loop)}-preserved", r"^(pub |bits)(?!.*" + re.escape(loop) + "-preserved )")
    once = block(lib, rf"way\.in-{op}\.is", r"^  \| |^\]")
    print(f"  {op:18}{arm[0]:6}{spec:6}{some:7} |{invariant:28}{answer:8}{spec + some + invariant + answer:8} |{once:25}{spec + some + once:8}")
print(f"\nAll specs and proofs, with a few lines that only join these: {sum(map(len, (specs, base, model, inv, lib, turn, once_, lanes, loads, tie)))}. The contracts in src/ aren't counted.")
