#!/usr/bin/env python3
"""Adds up what `kernel --asks` counted (src/asks.rt): how often programs ask for an object's number, or make an integer of its address.

    python3 asks.py FOLDER... [--phase N] [--places N]     tables over all programs in the folders (check.py and docs.py --asks)
    python3 asks.py --check KERNEL IMAGE                   the counters on tests/asks, whose numbers were said beforehand

--phase: 0 the program's own (the default), 1 Julia's parser and lowerer, 2 type inference as data, 3 `include` before the text is parsed.
"""
import argparse, collections, pathlib, re, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
Ask = collections.namedtuple("Ask", "phase kind what of by at times objects")


def read(path):
    """The objects made in each phase, and the questions."""
    made, asks = {}, []
    for line in path.read_text(errors="replace").splitlines():
        w = line.split("\t")
        if w[0] == "made":
            made[int(w[1])] = [int(x) for x in w[2:]]
        else:
            asks.append(Ask(int(w[1]), *w[2:7], int(w[7]), dict((o, int(n)) for o, n in (x.split(":") for x in w[8].split()))))
    return made, asks


def check(kernel, image):
    bad = 0
    for p in sorted((HERE / "tests/asks").glob("*.jl")):
        with tempfile.TemporaryDirectory() as t:
            subprocess.run([kernel, image, "run", str(p), "--asks", f"{t}/asks"], check=True, stdout=subprocess.DEVNULL)
            asks = [a for a in read(pathlib.Path(f"{t}/asks"))[1] if a.phase == 0]
        for kind, what, times, objects in re.findall(r"^# asks: (\S+) (\S+) (\d+) (\d+)$", p.read_text(), re.M):
            # the table of types that Base itself keeps isn't the program's
            these = [a for a in asks if (a.kind, a.what) == (kind, what)]
            got = (sum(a.times for a in these), len({o for a in these for o in a.objects}))
            bad += got != (int(times), int(objects))
            print(f"{'ok  ' if got == (int(times), int(objects)) else 'WRONG'} {p.stem}: {kind} {what}: {got[0]} times, {got[1]} objects; said {times} and {objects}")
    sys.exit(bad > 0)


def short(place):
    """A method's name with its file: Base's by its place there, the program's own as such."""
    if ".jl:" not in place:
        return place
    name, _, file = place.rpartition(" ")
    file = file.replace("../usr/share/julia/", "")
    return f"`{name.split('#')[1] if name.startswith('#') and name.count('#') > 1 else name}` {file}" if not file.startswith("/") else "the program itself"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("folders", nargs="+", type=pathlib.Path)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--phase", type=int, default=0)
    parser.add_argument("--places", type=int, default=10)
    o = parser.parse_args()
    if o.check:
        check(*map(str, o.folders))
    programs = {f"{d.name}/{p.stem}": read(p) for d in o.folders for p in sorted(d.glob("*.tsv"))}
    ids = ("objectid", "iddict", "idset")
    is_open = lambda a: a.kind == "integer" and a.what not in ("null", "same")
    rows = [
        ("an object's number: times", lambda a: a.kind in ids and a.what == "itself", False),
        ("... by `objectid` and `hash`", lambda a: a.kind == "objectid" and a.what == "itself", False),
        ("... by an `IdDict` or an `IdSet`", lambda a: a.kind in ids[1:] and a.what == "itself", False),
        ("... different objects", lambda a: a.kind in ids and a.what == "itself", True),
        ("the number of a value that holds objects: times", lambda a: a.kind in ids and a.what == "inside", False),
        ("... different objects inside", lambda a: a.kind in ids and a.what == "inside", True),
        ("a number that no address is in: times", lambda a: a.kind in ids and a.what == "none", False),
        ("the number of a pointer: times", lambda a: a.kind in ids and a.what == "pointer", False),
        ("a pointer into an object as an integer: times", lambda a: a.kind == "integer", False),
        ("... different objects", lambda a: a.kind == "integer", True),
        ("... against null: times", lambda a: a.kind == "integer" and a.what == "null", False),
        ("... against a pointer into the same object: times", lambda a: a.kind == "integer" and a.what == "same", False),
        ("... against a pointer into another object: times", lambda a: a.kind == "integer" and a.what in ("other", "outside"), False),
        ("... all else: times", lambda a: a.kind == "integer" and a.what == "-", False),
        ("... all but null and same: times", is_open, False),
        ("... all but null and same: different objects", is_open, True),
        ("another pointer as an integer: times", lambda a: a.kind == "no object", False),
        ("an integer as a pointer into an object: times", lambda a: a.kind == "pointer" and a.what == "-", False),
        ("an integer as another pointer: times", lambda a: a.kind == "pointer" and a.what != "-", False),
    ]

    def show(name, values):
        v = sorted(values)
        at = lambda q: v[min(len(v) - 1, int(q * len(v)))]
        most = max(programs, key=lambda n: found[n]) if v[-1] else "-"
        print(f"| {name} | {at(.5):,} | {at(.9):,} | {v[-1]:,} | {100 * sum(x == 0 for x in v) / len(v):.0f}% | {sum(v):,} | {most} |")

    print(f"{len(programs)} programs, phase {o.phase}\n\n| | median | 90% | most | with none | all together | which has most |\n|---|--:|--:|--:|--:|--:|---|")
    for i, name in ((0, "objects made"), (1, "... their bytes"), (2, "strings made")):
        found = {n: made.get(o.phase, [0] * 4)[i] for n, (made, _) in programs.items()}
        show(name, found.values())
    for name, test, objects in rows:
        found = {}
        for n, (_, asks) in programs.items():
            these = [a for a in asks if a.phase == o.phase and test(a)]
            found[n] = len({x for a in these for x in a.objects}) if objects else sum(a.times for a in these)
        show(name, found.values())
    for title, test in (("an object's number", lambda a: a.kind in ids and a.what in ("itself", "inside")), ("a pointer into an object as an integer", lambda a: a.kind == "integer"),
                        ("... all but null and same", is_open), ("an integer as a pointer into an object", lambda a: a.kind == "pointer" and a.what == "-")):
        times, where = collections.Counter(), collections.defaultdict(set)
        kept = collections.Counter()
        for n, (_, asks) in programs.items():
            for a in asks:
                if a.phase == o.phase and test(a):
                    key = (short(a.at), short(a.by), a.what)
                    times[key] += a.times
                    kept[key] += len(a.objects)
                    where[key].add(n)
        print(f"\nWhere: {title} ({sum(times.values()):,} times)\n\n| from | by | what | programs | times | objects |\n|---|---|---|--:|--:|--:|")
        for key in sorted(times, key=lambda k: (-len(where[k]), -times[k]))[:o.places]:
            print(f"| {key[0]} | {key[1]} | {key[2]} | {len(where[key])} | {times[key]:,} | {kept[key]:,} |")


main()
