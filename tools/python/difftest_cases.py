#!/usr/bin/env python3
"""difftest's cases, served to the engine in TypeScript (#1948): the generators stay in Python
(`difftest_gens/`, over `jtree.py`'s printer and templates) until each crate's are ported, and the
engine (`tools/typescript/src/difftest.ts`) asks this server for the cases they make.

    tools/python/difftest_cases.py --crates
        every crate's driver, binary and operations (sorted), as one line of JSON
    tools/python/difftest_cases.py CRATE [--only OP...]
        serves CRATE's cases, made from the operations given (all, sorted, by default)

A server reads a batch of requests up to a line `end`, then answers them in order and writes `end`,
until its input ends. It reads the whole batch first, so a large one can't fill both pipes at once.

    fuzz N SEED      N generated cases, drawn from one `random.Random(SEED)` as `difftest.py` draws them
    make HEX...      the case a stream of choices makes (`--replay`, and shrinking's candidates)
    gen NAME N SEED  N values of one generator, each from a fresh stream: for holding a generator ported
                     to TypeScript to its Python copy while both exist (#1971), for any crate
    ir N SEED        N of `ir_parity.ts`'s generated programs (#1967): each a `lowerrun` or, one in
                     four, a `typerun`, answered as its bytes in hex, for any crate

Each case is answered as one line: its operation line (`line`), a tab, and the stream it used, in hex
(`show_stream`). An operation line is all a case is to the engine: the driver and Julia read it, a
regression is one, and the decoders of `--refusals` read its first operand.
"""

import json
import random
import sys

from difftest import CRATES, GENERATORS, Choices, line, make_case, show_stream


def crates():
    """What the engine needs of each crate, in `CRATES`' order."""
    return {name: {"driver": spec["driver"], "binary": spec["binary"], "ops": sorted(spec["ops"])}
            for name, spec in CRATES.items()}


def answer(case, used):
    return f"{line(*case)}\t{show_stream(used)}"


def serve(spec, ops, request):
    """The answers to one request, a line each."""
    words = request.split()
    if words[:1] == ["fuzz"] and len(words) == 3:
        rng = random.Random(int(words[2]))
        out = []
        for _ in range(int(words[1])):
            c = Choices(rng=rng)
            out.append(answer(make_case(spec, ops, c), c.made))
        return out
    if words[:1] == ["gen"] and len(words) == 4:
        rng, gen, out = random.Random(int(words[3])), GENERATORS[words[1]], []
        for _ in range(int(words[2])):
            c = Choices(rng=rng)
            out.append(f"{line('', [gen(c)]).strip()}\t{show_stream(c.made)}")
        return out
    if words[:1] == ["ir"] and len(words) == 3:
        rng = random.Random(int(words[2]))
        out = []
        for _ in range(int(words[1])):
            c = Choices(rng=rng)
            t = (GENERATORS["lowerrun"] if c.draw(3) else GENERATORS["typerun"])(c)
            out.append(f"{t.to_bytes((t.bit_length() + 7) // 8, 'big').hex()}\t{show_stream(c.made)}")
        return out
    if words[:1] == ["make"]:
        c = Choices(given=[int(w, 16) for w in words[1:]])
        return [answer(make_case(spec, ops, c), c.made)]
    raise SystemExit(f"error: difftest_cases.py can't read the request `{request}`")


def main(argv):
    if argv == ["--crates"]:
        print(json.dumps(crates()))
        return 0
    if not argv or argv[0] not in CRATES or (len(argv) > 1 and argv[1] != "--only"):
        sys.exit("usage: difftest_cases.py --crates | CRATE [--only OP...]")
    spec = CRATES[argv[0]]
    ops = argv[2:] or sorted(spec["ops"])
    batch = []
    for request in sys.stdin:
        request = request.rstrip("\n")
        if request != "end":
            batch.append(request)
            continue
        out = [a for r in batch for a in serve(spec, ops, r)]
        sys.stdout.write("".join(a + "\n" for a in out) + "end\n")
        sys.stdout.flush()
        batch = []
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
