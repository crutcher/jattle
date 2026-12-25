#!/usr/bin/env python3
"""The examples in the documentation of Julia's `Base`, as programs, on the kernel and on rc1.

    docs.py KERNEL IMAGE JULIA OUT [--jobs N] [--seconds N] [--only TEXT] [--ours | --mixed] [--native FOLDER] [--names FILE] [--asks FOLDER]

Every `jldoctest` block with `julia>` prompts under JULIA's share/julia/base is one program (blocks of a file with the same label are one).
It evaluates each input at top level and prints what the REPL would show, or the error's text. Both sides run the same program, so what the
documentation says the output is doesn't count. OUT keeps the programs and both outputs, and `table.tsv`: a line for each program.
--names: only the programs named in FILE, one a line. --asks: a file of counts for each program, for asks.py. --native: what rc1 printed is kept there, and used again for the same program.
--ours: on the kernel, each input goes through Verne's own front end (`crates/verne/lower`); the loop around the inputs, which it can't
lower, still goes through Julia's, so there the kernel's program differs from rc1's in one call. --mixed: so too, but a statement that it refuses goes to Julia's, by itself.
"""
import argparse, hashlib, json, os, re, subprocess
from concurrent.futures import ThreadPoolExecutor

DRIVER = '''for s in INPUTS
    try
        r = include_string(Main, s, "REPL")
        (r === nothing || endswith(rstrip(s), ';')) || (show(IOContext(stdout, :limit => true, :module => Main), MIME("text/plain"), r); println())
    catch e
        while e isa LoadError; e = e.error; end
        print("ERROR: "); showerror(stdout, e); println()
    end
end
'''


# the same loop, with the input read by the kernel's C function `verne_include` (src/front.rt)
OURS = DRIVER.replace('include_string(Main, s, "REPL")', 'ccall(:verne_include, Any, (Any, Any, Any), Main, s, "REPL")')
assert OURS != DRIVER


def inputs(block):
    """The inputs after the prompts, each with its continuation lines."""
    out, open_ = [], False
    for line in block.split("\n"):
        if line.startswith("julia> "):
            out.append(line[7:]); open_ = True
        elif open_ and (line.startswith("       ") and line.strip()):
            out[-1] += "\n" + line[7:]
        elif open_ and not line.strip():
            # an empty line belongs to the input if more of it follows
            out[-1] += "\n"
        else:
            open_ = False
    return [x.rstrip("\n") for x in out]


def blocks(base):
    for folder, _, files in sorted(os.walk(base)):
        for f in sorted(files):
            if not f.endswith(".jl"):
                continue
            path = os.path.join(folder, f)
            text = open(path, encoding="utf-8").read()
            named = {}
            for i, m in enumerate(re.finditer(r"^([ \t]*)```jldoctest([^\n]*)\n(.*?)^\1```", text, re.M | re.S)):
                pad = m.group(1)
                body = "\n".join(l[len(pad):] if l.startswith(pad) else l for l in m.group(3).split("\n"))
                # inside of a docstring that isn't raw, `\\\\` stands for one backslash and `\\$` for a dollar
                body = body.replace("\\\\", "\0").replace("\\$", "$").replace('\\"', '"').replace("\0", "\\")
                xs = inputs(body)
                if not xs:
                    continue
                label = m.group(2).split(";")[0].strip()
                key = label or str(i)
                named.setdefault(key, []).extend(xs)
            name = os.path.relpath(path, base)[:-3].replace("/", "_")
            for k, xs in named.items():
                yield f"{name}-{re.sub(r'[^A-Za-z0-9]+', '_', k)}", xs


def main():
    a = argparse.ArgumentParser()
    a.add_argument("kernel"); a.add_argument("image"); a.add_argument("julia"); a.add_argument("out")
    a.add_argument("--jobs", type=int, default=8); a.add_argument("--seconds", type=int, default=60); a.add_argument("--only", default="")
    a.add_argument("--ours", action="store_true"); a.add_argument("--mixed", action="store_true"); a.add_argument("--native", default="")
    a.add_argument("--names", default=""); a.add_argument("--asks", default="")
    a = a.parse_args()
    base = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(a.julia))), "share/julia/base")
    os.makedirs(a.out, exist_ok=True)
    if a.asks:
        a.asks = os.path.realpath(a.asks)
        os.makedirs(a.asks, exist_ok=True)
    os.makedirs(a.native or a.out, exist_ok=True)
    names = set(open(a.names).read().split()) if a.names else None
    programs = [(n, xs) for n, xs in blocks(base) if a.only in n and (names is None or n in names)]

    def run(cmd, out):
        # into a file: rc1 lets other tasks run while it writes to a pipe
        with open(out, "wb") as f:
            try:
                p = subprocess.run(["nice", "-n", "19"] + cmd, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.PIPE, timeout=a.seconds, cwd=a.out)
                status, err = p.returncode, p.stderr.decode(errors="replace")
            except subprocess.TimeoutExpired as e:
                status, err = "time", (e.stderr or b"").decode(errors="replace")
        # an address is chance
        return re.sub(rb"0x[0-9a-f]{16}", b"0x..", open(out, "rb").read()), status, err

    def native(path, name):
        kept = os.path.join(a.native or a.out, f"{name}-{hashlib.sha256(open(path, 'rb').read() + a.julia.encode()).hexdigest()[:16]}")
        if not (a.native and os.path.exists(kept + ".status")):
            _, status, _ = run([a.julia, "-O1", "--startup-file=no", path], kept + ".rc1")
            if status == "time":
                return b"", status
            with open(kept + ".status", "w") as f:
                f.write(str(status))
        return re.sub(rb"0x[0-9a-f]{16}", b"0x..", open(kept + ".rc1", "rb").read()), int(open(kept + ".status").read())

    def one(item):
        name, xs = item
        path = os.path.join(a.out, name + ".jl")
        quoted = ",\n    ".join(json.dumps(x, ensure_ascii=False).replace("$", "\\$") for x in xs)
        with open(path, "w", encoding="utf-8") as f:
            f.write(f"const INPUTS = String[\n    {quoted}]\n{DRIVER}")
        want, ws = native(path, name)
        if a.ours or a.mixed:
            path = path[:-3] + ".ours.jl"
            with open(path, "w", encoding="utf-8") as f:
                f.write(f"const INPUTS = String[\n    {quoted}]\n{OURS}")
        got, gs, err = run([a.kernel, a.image, "run", path, "--stats"] + ["--mixed"] * a.mixed + (["--asks", os.path.join(a.asks, name + ".tsv")] if a.asks else []), path[:-3] + ".kernel")
        if a.mixed:
            with open(path[:-3] + ".refused", "w") as f:
                f.writelines(l + "\n" for l in err.split("\n") if l.startswith("our front end refuses: "))
        lost = "our front end: a keyword call without its names" in err
        if gs == 70 or gs == "time":
            why = next((l for l in err.split("\n") if l.startswith("kernel: ")), "out of time")[:240]
            # what came before the stop has to be a beginning of what rc1 printed
            return name, len(xs), ("stopped" if want.startswith(got) else "wrong"), why + " [nameless]" * lost
        by = re.search(r"(\d+) statements lowered by our front end, (\d+) by Julia's lowerer(?:, (\d+))?", err)
        return name, len(xs), ("same" if want == got and ws == gs else "wrong"), f"status {ws} and {gs}" + (f", {by.group(1)} lowered by ours, {by.group(2)} by Julia's, {by.group(3)} refused" if by and (a.ours or a.mixed) else "") + " [nameless]" * lost

    with ThreadPoolExecutor(a.jobs) as pool:
        rows = list(pool.map(one, programs))
    for kind in ("wrong", "stopped"):
        for n, k, how, why in rows:
            if how == kind:
                print(f"{kind:8} {n}: {why}")
    with open(os.path.join(a.out, "table.tsv"), "w") as f:
        f.writelines("\t".join([n, how, why, str(k)]) + "\n" for n, k, how, why in rows)
    count = lambda kind: sum(r[2] == kind for r in rows)
    print(f"{len(rows)} programs with {sum(r[1] for r in rows)} inputs: {count('same')} the same, {count('stopped')} stopped, {count('wrong')} differ")


main()
