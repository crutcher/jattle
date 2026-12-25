#!/usr/bin/env python3
"""How many programs that nobody of us chose does the definition get right?

    yardstick.py collect WORK            the programs: WORK/in/C001.in, ... (scripts), D0001.in, ... (examples of the documentation), and names.json
    yardstick.py rc1 WORK [NAME]         runs each as it stands in rc1, twice: WORK/rc1/ID.json (NAME: another folder, for another machine)
    yardstick.py export WORK [IDS]       lowers and exports each, with what `Base` it reaches: WORK/project/src/ID.antt and RunID.antt
    yardstick.py judge WORK [IDS]        lets the checker run them, the cheap ones first: WORK/said/ID.json
    yardstick.py table WORK              sorts them, and writes WORK/table.tsv

Each stage keeps what is done, and does what is missing. NPROC says how many at once. A program is one image, in a Julia of its own.
`judge` needs only WORK/project, AnTT and Python, so it can run on another machine: ANTT, LIB (Rattle's antt/lib), LOGIC (rattle/logic/semantics).

**A program counts as right only if two comparisons say so:** the checker, which compares the state's ending and streams with what the image says rc1
did, and `table`, which reads what the definition wrote off the checker's answer and compares it with what rc1 wrote when it ran the untouched file.
"""
import json, os, pathlib, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

HERE = pathlib.Path(__file__).resolve().parent
D = pathlib.Path(os.environ.get("DEFINITION", HERE.parent / "definition"))
sys.path.insert(0, str(HERE.parent / "definition" / "tools"))
JULIA = [os.environ.get("JULIA", os.path.expanduser("~/.local/opt/julia-1.14.0-rc1/bin/julia")), "-O1", "--startup-file=no", "--threads=1,0"]
QUICKLY = [JULIA[0], "-O0", *JULIA[2:]]       # the exporter spends its time compiling itself
NPROC, MOVES = int(os.environ.get("NPROC", 6)), int(os.environ.get("MOVES", 1000000))
stage, W = sys.argv[1], pathlib.Path(sys.argv[2]).resolve()
SEP = "\n\x01\n"

def run(cmd, cwd, limit, env=None):
    t = time.time()
    try:
        r = subprocess.run(["nice", "-n", "19"] + cmd, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True, timeout=limit, env=dict(os.environ, **(env or {})))
        return r.returncode, r.stdout, r.stderr, time.time() - t
    except subprocess.TimeoutExpired as e:
        return "time", e.stdout or b"", e.stderr or b"", time.time() - t

def ids(folder, end):
    have = sorted(p.name[:-len(end)] for p in (W / folder).glob("*" + end))
    return [i for i in have if len(sys.argv) < 4 or stage == "rc1" or any(re.fullmatch(p, i) for p in sys.argv[3].split(","))]

def each(f, xs):
    done, t = [], time.time()
    with ThreadPoolExecutor(NPROC) as pool:
        for r in pool.map(f, xs):
            done.append(r)
            if len(done) % 50 == 0: print(f"... {len(done)} of {len(xs)}, {time.time() - t:.0f} s", flush=True)
    return done

# ---- The programs

def inputs(block):       # as crates/verne/kernel/tests/docs/docs.py finds them: what stands after the prompts, each with its continuation lines
    out, open_ = [], False
    for line in block.split("\n"):
        if line.startswith("julia> "): out.append(line[7:]); open_ = True
        elif open_ and line.startswith("       ") and line.strip(): out[-1] += "\n" + line[7:]
        elif open_ and not line.strip(): out[-1] += "\n"
        else: open_ = False
    return [x.rstrip("\n") for x in out]

def examples(base):
    for folder, _, files in sorted(os.walk(base)):
        for f in sorted(f for f in files if f.endswith(".jl")):
            path = os.path.join(folder, f); named = {}
            for i, m in enumerate(re.finditer(r"^([ \t]*)```jldoctest([^\n]*)\n(.*?)^\1```", open(path, encoding="utf-8").read(), re.M | re.S)):
                body = "\n".join(l.removeprefix(m.group(1)) for l in m.group(3).split("\n"))
                xs = inputs(body.replace("\\\\", "\0").replace("\\$", "$").replace('\\"', '"').replace("\0", "\\"))
                if xs: named.setdefault(m.group(2).split(";")[0].strip() or str(i), []).extend(xs)
            for k, xs in named.items():
                yield f"{os.path.relpath(path, base)[:-3].replace('/', '_')}-{re.sub(r'[^A-Za-z0-9]+', '_', k)}", xs

def collect():
    (W / "in").mkdir(parents=True, exist_ok=True)
    root, names = HERE.parents[3], {}
    for letter, folder in (("C", "run"), ("U", "unsupported")):
        for n, p in enumerate(sorted((root / "tests/conformance" / folder).glob("*.jl")), 1):
            names[f"{letter}{n:03}"] = f"{folder}/{p.stem}"
            shutil.copy(p, W / "in" / f"{letter}{n:03}.in")
    base = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(JULIA[0]))), "share/julia/base")
    for n, (name, xs) in enumerate(examples(base), 1):
        names[f"D{n:04}"] = name
        (W / "in" / f"D{n:04}.in").write_text("".join(x + SEP for x in xs), encoding="utf-8")
    (W / "names.json").write_text(json.dumps(names, indent=0))
    print({k: sum(i[0] == k for i in names) for k in "CUD"})

# ---- rc1

def rc1(name="rc1"):
    out = W / name; out.mkdir(exist_ok=True)
    def one(i):
        if (out / f"{i}.json").exists(): return
        room = W / "room" / name / i; room.mkdir(parents=True, exist_ok=True)       # an example may write files
        cmd = JULIA + ([str(HERE / "show_inputs.jl")] if i[0] == "D" else []) + [str(W / "in" / f"{i}.in")]
        a, b = (run(cmd, room, 60) for _ in range(2))
        (out / f"{i}.json").write_text(json.dumps([dict(status=r[0], out=list(r[1]), err=r[2].decode(errors="replace")) for r in (a, b)]))
    each(one, ids("in", ".in"))

# ---- Images

def export():
    from running import RUNNER, listed
    src = W / "project" / "src"; src.mkdir(parents=True, exist_ok=True)
    copy = W / "project" / "julia" / "src"
    if not copy.exists():            # the definition that is measured, fixed when the first image is made
        copy.mkdir(parents=True)
        modules = [l for l in (D / "src/Lib.antt").read_text().splitlines() if not re.search(r"Image$|mod Examples$|mod Table$", l)]
        (copy / "Lib.antt").write_text("\n".join(modules) + "\n")
        for l in modules:
            if l.startswith("pub mod "): shutil.copy(D / "src" / f"{l.split()[2]}.antt", copy)
        (src / "Lib.antt").write_text("")
    for f in ("lowered", "logs"): (W / f).mkdir(exist_ok=True)
    as_term = lambda t: "(" + " ∷ ".join(map(str, t.encode())) + " ∷ [])"
    now = int.from_bytes(__import__("struct").pack(">d", 1.8e9), "big")
    def one(i):
        log = W / "logs" / f"{i}.export"
        if log.exists(): return
        docs = i[0] == "D"
        code, _, err, _ = run(JULIA + [str(HERE / "lower.jl")] + ["--docs"] * docs + [str(W / "in" / f"{i}.in"), str(W / "lowered" / f"{i}.jls")], W / "lowered", 60)
        cant = sorted(set(re.findall(r"^CANT (.*)", err.decode(errors="replace"), re.M)))
        if cant or code != 0:
            log.write_text("CANT " + ("; ".join(cant) or f"lowering ended with {code}: {err.decode(errors='replace')[:300]}")); return
        text = (HERE / "wrapped.jl").read_text().replace("@DOCS@", str(docs).lower()).replace("@PATH@", json.dumps(str(W / "lowered" / f"{i}.jls")))
        (W / "lowered" / f"{i}.jl").write_text(text)
        code, out, err, took = run(QUICKLY + [str(D / "tools/export.jl"), "--batch", str(W / "lowered" / f"{i}.jl"), str(src)], W / "lowered", 900)
        out, err, image = out.decode(errors="replace"), err.decode(errors="replace"), src / f"{i}Image.antt"
        left = re.findall(r"^\s+t001: (.*)", out, re.M)
        if code != 0 or left or not image.exists():
            image.unlink(missing_ok=True)
            log.write_text("CANT " + (left[0] if left else f"the exporter ended with {code}: {(err.strip().splitlines() or [''])[0][:300]}") + "\n" + out + err); return
        s, terms = image.read_text(), []
        runner = RUNNER % dict(name=i, moves=MOVES, now=now, time=as_term("time"), missing=as_term("this image has no method for the call, and rc1 may have one"))
        for part, f in (("calls", "right"), ("throws", "thrown"), ("leavers", "left")):
            if listed(s, part)[0]: terms.append(part); runner += f"\nabbrev pub answer : Report\nanswer = report {f} (nth {part} 0)\n"
        assert len(terms) == 1, (i, terms)
        # an answer shows what was written also if it's right, so that `table` can compare it with the untouched run
        runner = runner.replace("(1, n, none, [], [])", "(1, n, some x, all_said o [], all_said e [])")
        (src / f"Run{i}.antt").write_text(runner)
        log.write_text(f"OK {took:.0f} s {terms[0]}\n{out}{err}")
    each(one, ids("in", ".in"))
    logs = [(W / "logs" / f"{i}.export").read_text().split("\n")[0] for i in ids("logs", ".export")]
    print(len(logs), "tried,", sum(l.startswith("OK") for l in logs), "exported")

# ---- The checker

def judge():
    lib, logic, antt = (os.environ[x] for x in ("LIB", "LOGIC", "ANTT"))
    mounts = {"std": lib, "native": f"{lib}/native", "text": f"{lib}/native-text", "RattleIeee": f"{logic}/ieee", "RattleIntegers": f"{logic}/integers"}
    project, said = W / "project", W / "said"; said.mkdir(exist_ok=True)
    conf = lambda name, m: json.dumps({"name": name, "mounts": m, "native-extensions": ["nat", "char", "string"]})
    (project / "julia/antt-project.json").write_text(conf("julia", mounts))
    (project / "antt-project.json").write_text(conf("many", dict(mounts, julia=str(project / "julia"))))
    env = {"ANTT_CACHE_DIR": str(W / "cache")}
    images = [i for i in ids_all("project/src", ".antt") if i != "Lib"]
    (project / "src/Lib.antt").write_text("".join(f"pub mod {i}\n" for i in images))
    # ROUNDS: gigabytes, seconds, at once
    rounds = [tuple(map(int, r.split(":"))) for r in os.environ.get("ROUNDS", "3:60:9,8:200:4,20:900:1").split(",")]
    todo = [i[3:] for i in images if i.startswith("Run") and wanted(i[3:])]
    for room, limit, at_once in rounds:
        def one(i):
            f = said / f"{i}.json"
            if f.exists(): return
            code, out, err, took = run([antt, "nf", "--whole", "--memory-limit", f"{room}GiB", "--step-limit", "200000000000", f"src/Run{i}.antt", "answer"], project, limit, env)
            if code == 0 and out.strip():
                f.write_text(json.dumps(dict(out=out.decode(), took=round(took, 1), room=room)))
            else:
                (said / f"{i}.not").write_text(json.dumps(dict(code=code, err=err.decode(errors="replace")[-600:], room=room, limit=limit, took=round(took, 1))))
        t = time.time(); left = [i for i in todo if not (said / f"{i}.json").exists()]
        with ThreadPoolExecutor(at_once) as pool: list(pool.map(one, left))
        now_left = [i for i in left if not (said / f"{i}.json").exists()]
        print(f"{room} GB, {limit} s: {len(left)} to run, {len(now_left)} without an answer, {time.time() - t:.0f} s", flush=True)

def wanted(i): return len(sys.argv) < 4 or any(re.fullmatch(p, i) for p in sys.argv[3].split(","))
def ids_all(folder, end): return sorted(p.name[:-len(end)] for p in (W / folder).glob("*" + end))

# ---- The table

ADDRESS = re.compile(rb"0x[0-9a-f]{16}")       # an address is chance
def read_answer(text):       # what the checker printed: its verdict, the moves left, the ending, and the two texts
    t = re.sub(r"\s+", " ", re.sub(r"\b(?:julia\.State|std\.Option|std\.List)\.", "", text)).strip()
    m = re.fullmatch(r"\((\d+), (\d+), (.*), ((?:\d+ ∷ )*\[\]), ((?:\d+ ∷ )*\[\])\)", t)
    if not m: return None
    as_bytes = lambda x: bytes(int(n) for n in re.findall(r"\d+", x))
    readable = lambda x: re.sub(r"\((?:\d+ ∷ )+\[\]\)", lambda k: '"' + as_bytes(k.group(0)).decode(errors="replace") + '"', x)
    return int(m.group(1)), int(m.group(2)), readable(m.group(3)), as_bytes(m.group(4)), as_bytes(m.group(5))

def sort_one(i):         # its class, why, and its moves
    a, b = json.loads((W / "rc1" / f"{i}.json").read_text())
    clean = lambda x: ADDRESS.sub(b"0x..", x)
    want = clean(bytes(a["out"]))
    log = (W / "logs" / f"{i}.export").read_text().split("\n")[0]
    if a["out"] != b["out"] and want != clean(bytes(b["out"])): return "chance", "rc1 itself prints something else each time", ""
    if log.startswith("CANT"): return "not wrapped", log[5:], ""
    f = W / "said" / f"{i}.json"
    if not f.exists():
        n = W / "said" / f"{i}.not"
        if not n.exists(): return "not run", "", ""
        n = json.loads(n.read_text())
        return "too long", f"no answer in {n['limit']} s and {n['room']} GB", ""
    got = read_answer(json.loads(f.read_text())["out"])
    if got is None: return "not read", "", ""
    verdict, left, ending, out, err = got
    out, moves = clean(out), MOVES - left
    if verdict == 3: return "too long", f"not over after {MOVES} moves", moves
    m = re.match(r"some \(*stops \(?(\w+)(.*)", ending)
    if m:           # what it had written has to be a beginning of what rc1 wrote
        return ("stops" if want.startswith(out) else "differs"), f"{m.group(1)}: {m.group(2).strip(' ()')[:300]}" + ("" if want.startswith(out) else f"; after writing {out[-80:]!r}"), moves
    if verdict == 1 and out == want: return "right", "", moves
    if verdict == 1: return "wrapping", f"as the wrapped program in rc1, but the untouched one writes {want[-80:]!r}, not {out[-80:]!r}", moves
    if verdict == 4 and out == want: return "right", "an address, or stream 2", moves
    k = next((k for k in range(min(len(out), len(want))) if out[k] != want[k]), min(len(out), len(want)))
    return "differs", (f"at byte {k}: {out[max(0, k-30):k+60]!r}, rc1 {want[max(0, k-30):k+60]!r}" if out != want else f"writes the same, and ends otherwise: {ending[:200]}"), moves

def table():
    from collections import Counter
    names = json.loads((W / "names.json").read_text()); rows = {i: sort_one(i) for i in names if (W / "logs" / f"{i}.export").exists()}
    (W / "table.tsv").write_text("".join(f"{i}\t{names[i]}\t{c}\t{m}\t{w}\n" for i, (c, w, m) in rows.items()))
    kinds = ["right", "stops", "too long", "differs", "wrapping", "chance", "not wrapped", "not run", "not read"]
    print("| | tried | " + " | ".join(kinds) + " |")
    for part, letters in (("run", "C"), ("unsupported", "U"), ("documentation", "D"), ("all", "CUD")):
        c = Counter(r[0] for i, r in rows.items() if i[0] in letters)
        ended = c["right"] + c["stops"] + c["differs"]
        print(f"| {part} | {sum(c.values())} | " + " | ".join(str(c[k]) for k in kinds) + f" | right of ended or stopped: {100 * c['right'] / max(1, ended):.1f}%")

if __name__ == "__main__":
    {"collect": collect, "rc1": lambda: rc1(*sys.argv[3:4]), "export": export, "judge": judge, "table": table}[stage]()
