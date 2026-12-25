#!/usr/bin/env python3
"""The examples in the documentation of Julia's `Base`, as programs, on the kernel and on rc1.

    docs.py KERNEL IMAGE JULIA OUT [--jobs N] [--seconds N] [--only TEXT]

Every `jldoctest` block with `julia>` prompts under JULIA's share/julia/base is one program (blocks of a file with the same label are one).
It evaluates each input at top level and prints what the REPL would show, or the error's text. Both sides run the same program, so what the
documentation says the output is doesn't count. OUT keeps the programs and both outputs.
"""
import argparse, json, os, re, subprocess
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
    a = a.parse_args()
    base = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(a.julia))), "share/julia/base")
    os.makedirs(a.out, exist_ok=True)
    programs = [(n, xs) for n, xs in blocks(base) if a.only in n]

    def run(cmd, out):
        # into a file: rc1 lets other tasks run while it writes to a pipe
        with open(out, "wb") as f:
            try:
                p = subprocess.run(["nice", "-n", "19"] + cmd, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.PIPE, timeout=a.seconds, cwd=a.out)
                status, err = p.returncode, p.stderr.decode(errors="replace")
            except subprocess.TimeoutExpired:
                status, err = "time", ""
        # an address is chance
        return re.sub(rb"0x[0-9a-f]{16}", b"0x..", open(out, "rb").read()), status, err

    def one(item):
        name, xs = item
        path = os.path.join(a.out, name + ".jl")
        quoted = ",\n    ".join(json.dumps(x, ensure_ascii=False).replace("$", "\\$") for x in xs)
        with open(path, "w", encoding="utf-8") as f:
            f.write(f"const INPUTS = String[\n    {quoted}]\n{DRIVER}")
        want, ws, _ = run([a.julia, "-O1", "--startup-file=no", path], path[:-3] + ".rc1")
        got, gs, err = run([a.kernel, a.image, "run", path], path[:-3] + ".kernel")
        if gs == 70 or gs == "time":
            why = next((l for l in err.split("\n") if l.startswith("kernel: ")), "out of time")[:110]
            # what came before the stop has to be a beginning of what rc1 printed
            return name, len(xs), ("stopped" if want.startswith(got) else "wrong"), why
        return name, len(xs), ("same" if want == got and ws == gs else "wrong"), f"status {ws} and {gs}"

    with ThreadPoolExecutor(a.jobs) as pool:
        rows = list(pool.map(one, programs))
    for kind in ("wrong", "stopped"):
        for n, k, how, why in rows:
            if how == kind:
                print(f"{kind:8} {n}: {why}")
    count = lambda kind: sum(r[2] == kind for r in rows)
    print(f"{len(rows)} programs with {sum(r[1] for r in rows)} inputs: {count('same')} the same, {count('stopped')} stopped, {count('wrong')} differ")


main()
