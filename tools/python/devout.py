"""The `.dev` output of a Rattle crate, parsed (#138): its open goals, with the facts each may use,
and its other errors. `tools/python/answer_unfolded.py` answers some. This copy stays, as #829 decided,
until `answer_unfolded.py` is ported: `tools/typescript/lib/devout.ts` is the same in TypeScript, and
`tools/typescript/src/goals.ts` summarizes the goals.

    from devout import run, parse
    for item in parse(run("//crates/math/nat:nat", "add_")):
        ...   # ("goals", function, location, [(goal, line, claim, facts, block)]) or ("error", text)
"""

import re
import subprocess

from toolkit import ROOT

ANSI = re.compile(r"\x1b\[[0-9;]*m")


def run(target, only):
    """The .dev output of a target, without colour."""
    cmd = ["bazel", "run", target + ".dev", "--"]
    if only:
        cmd += ["--only", only]
    done = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT)
    return ANSI.sub("", done.stdout + done.stderr)


def top_level(text, sep=";"):
    """Splits `text` at `sep` where no bracket is open."""
    parts, depth, start = [], 0, 0
    for i, c in enumerate(text):
        if c in "{([⟦":
            depth += 1
        elif c in "})]⟧":
            depth -= 1
        elif c == sep and depth == 0:
            parts.append(text[start:i])
            start = i + 1
    parts.append(text[start:])
    return [p.strip() for p in parts if p.strip()]


def fields(body, prefix=""):
    """The field paths of a record type `{ a : T; b : { c : U; } }`, or of a clause list `⟦value : ..; trimmed : ..⟧`."""
    body = body.strip()
    out = []
    if body.startswith("⟦"):
        inner = body[1:body.index("⟧")] if "⟧" in body else body[1:]
        names = [p.split(" : ", 1)[0].strip() for p in top_level(inner)]
        if all(re.fullmatch(r"[\w-]+", n) for n in names) and len(names) > 1:
            return [prefix + n for n in names]
        return [prefix.rstrip(".")] if prefix else []
    if not body.startswith("{"):
        return [prefix.rstrip(".")] if prefix else []
    inner = body[1:body.rindex("}")] if "}" in body else body[1:]
    for part in top_level(inner):
        if " : " not in part:
            if re.fullmatch(r"[\w-]+", part):
                out.append(prefix + part)
            continue
        name, typ = part.split(" : ", 1)
        name = name.strip()
        if not re.fullmatch(r"[\w-]+", name):
            continue
        typ = typ.strip()
        if typ.startswith("{") or typ.startswith("⟦"):
            sub = fields(typ, prefix + name + ".")
            out.extend(sub or [prefix + name])
        else:
            out.append(prefix + name)
    return out


FACT = re.compile(r"^ {6}([\w-]+) : (.*)$")
GOAL = re.compile(r"^ {4}goal ([\w-]+), line (\d+) : (.*)$")
ERROR = re.compile(r"^error: `([\w-]+)` has goals that its tactic doesn't prove")
SKIP = {"this-call", "target", "target-width", "wide_words"}


def parse(text):
    """Yields ('goals', function, location, [(goal, line, claim, facts, block)]) and ('error', text)."""
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        line = lines[i]
        m = ERROR.match(line)
        if m:
            fn = m.group(1)
            loc = lines[i + 1].strip().lstrip("-> ").strip() if i + 1 < len(lines) else ""
            facts, goals, block = {}, [], []
            i += 1
            while i < len(lines) and not lines[i].startswith("error") and "answer each goal" not in lines[i]:
                l = lines[i]
                block.append(l)
                g = GOAL.match(l)
                f = FACT.match(l)
                if g:
                    goals.append((g.group(1), g.group(2), g.group(3), dict(facts), list(block)))
                elif l.strip().startswith("-- no longer known:"):
                    for gone in l.split(":", 1)[1].split(","):
                        facts.pop(gone.strip(), None)
                elif f and f.group(1) not in SKIP:
                    facts[f.group(1)] = fields(f.group(2), f.group(1) + ".") or [f.group(1)]
                i += 1
            yield ("goals", fn, loc, goals)
            continue
        if line.startswith("error"):
            chunk = [line]
            i += 1
            while i < len(lines) and not lines[i].startswith("error") and lines[i].strip():
                chunk.append(lines[i])
                i += 1
            yield ("error", "\n".join(chunk))
            continue
        i += 1
