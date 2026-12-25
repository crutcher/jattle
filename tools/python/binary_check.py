#!/usr/bin/env python3
"""Runs the built `verne` binary on the conformance programs, as `verne FILE`, and checks what it
writes against Julia's (#313).

    tools/python/binary_check.py        after `bazel build //crates/verne/cli/verne`

`cli::session` is proved to give the effects of a run; the binary's `main` only performs them. This
checks that the binary, through the OS, writes what Julia does:
- `tests/conformance/syntax_errors`: its whole stderr is the `.err` file, and it exits 1;
- `tests/conformance/reports` (#642): likewise, the `.err` file being Julia's stderr less its stack
  trace;
- `tests/conformance/run`: its stdout is the `.out` file's output, its stderr starts with the `.out`
  file's warnings, then `ERROR: LoadError: ` and the status line when that isn't `ok`, and it exits
  0 only for `ok`.
Each program is compared by its `# compare:` modes, or its folder's (`tools/typescript/src/compare.ts`,
#1535), as `tests/conformance/regenerate.sh` wrote the expectation: the binary's output is normalised by
the same library, except for `paths`, which this checks more strictly by putting the path into the
expectation (`named`). Output that differs from the expectation byte for byte is then held to it by the
library's `agree` (#1634): by the float relation for a `float` program, and with the program's entries
in `tests/conformance/profile_differences.txt` applied. A `merged` program with a `.merged` file is also run with both streams in one
pipe, which must give that file up to its first `ERROR: `: the streams' writes are in Julia's
order (#957).
Programs in `run/known_differences.txt` and `reports/known_differences.txt` are skipped, as the
conformance test expects them to differ.

Every check runs twice (#1566): as `verne FILE`, by the default evaluator (the recursion), and as
`verne --machine FILE`, by the machine. `verne --help` must write the usage to stdout and exit 0.
Programs that never end (`ENDLESS`, #921) must write what they print while they run, and one that prints
for ever must keep its memory: by both evaluators, as the recursion tells each step's output as it ends.
"""
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import threading
import time

from toolkit import ROOT
from crate_dirs import crate_dir, crate_dirs, crate_path, label
BINARY = ROOT / "bazel-bin" / crate_path("cli") / "verne" / "verne"
RUN = ROOT / "tests" / "conformance" / "run"
SYNTAX = ROOT / "tests" / "conformance" / "syntax_errors"
REPORTS = ROOT / "tests" / "conformance" / "reports"


# The passes: the options before FILE, and the name a failure is reported under (#1566).
PASSES = [((), ""), (("--machine",), " [--machine]")]


def run(source, work, given="FILE", home="", flags=()):
    """`verne FLAGS FILE` on a copy of `source` named FILE, with the path given as `given` and `HOME`
    as `home`: its stdout, stderr and status. An empty `HOME` is no home directory, for Julia too."""
    (work / "FILE").write_bytes(source.read_bytes())
    env = dict(os.environ, HOME=home)
    done = subprocess.run([str(BINARY), *flags, given], cwd=work, capture_output=True, env=env)
    return done.stdout, done.stderr, done.returncode


def run_merged(source, work, flags=()):
    """What `verne FLAGS FILE` writes with stdout and stderr in one pipe, cut by the `merged` mode."""
    (work / "FILE").write_bytes(source.read_bytes())
    done = subprocess.run([str(BINARY), *flags, "FILE"], cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          env=dict(os.environ, HOME=""))
    return normal(source, done.stdout, work, merged=True)


COMPARE = ["bun", str(ROOT / "tools/typescript/src/compare.ts")]
# The modes that change output here: `paths` is checked through `named`, and `exact` changes nothing.
NORMALISING = {"frames", "worlds", "gensyms", "addresses"}
MODES = {}


def read_modes(sources):
    """Each program's modes, from the library in one call."""
    done = subprocess.run([*COMPARE, "modes", *map(str, sources)], capture_output=True, text=True)
    if done.returncode:
        sys.exit(done.stderr.strip())
    for line in done.stdout.splitlines():
        path, modes = line.split("\t")
        MODES[path] = set(modes.split())


def normal(source, output, work, merged=False):
    """The binary's output normalised by the program's modes, as regenerate.sh normalised Julia's (all
    but `paths`); `merged`: the output is both streams in one pipe."""
    if not merged and not MODES[str(source)] & NORMALISING:
        return output
    done = subprocess.run([*COMPARE, "normalize", "--without", "paths", "--as", str(work.resolve() / "FILE")]
                          + (["--merged"] if merged else []) + [str(source)], input=output, capture_output=True)
    if done.returncode:
        sys.exit(done.stderr.decode().strip())
    return done.stdout


def same(source, got, want, work):
    """Whether output `got` agrees with the expectation `want`: byte for byte, or else by the library's
    `agree`, which applies the program's profile differences and, for a `float` program, the float
    relation (#1634)."""
    if got == want:
        return True
    (work / "want").write_bytes(want)
    (work / "got").write_bytes(got)
    done = subprocess.run([*COMPARE, "agree", str(source), str(work / "want"), str(work / "got")], capture_output=True)
    if done.returncode not in (0, 1):
        sys.exit(done.stderr.decode().strip())
    return done.returncode == 0


def starts_like(source, got, want, work):
    """Whether output `got` starts with the lines `want` (each ending in a newline), as `same` says."""
    if got.startswith(want):
        return True
    n = want.count(b"\n")
    head = b"".join(line + b"\n" for line in got.split(b"\n")[:n]) if got.count(b"\n") >= n else got
    return same(source, head, want, work)


# Programs that never end (#921), each with the options it is checked under: a print, then a loop, by
# either evaluator (the print is a statement of its own, so even the recursion writes it before the loop);
# and a loop that prints, by the machine only, which writes inside a statement (the recursion, the
# default, writes a statement's output when it ends, so it writes none of this one's).
ENDLESS = [("a loop after a print", "println(1); while true end\n", 1, [[], ["--machine"]]),
           ("a loop that prints", "i = 0\nwhile true\n  global i = i + 1\n  println(i)\nend\n", 40000, [[], ["--machine"]])]


def endless(work):
    """What is wrong with how verne runs programs that never end, and the number of runs: each must write
    its first lines while it runs, and one that prints for ever must not grow (its peak, once it has
    written 40,000 lines)."""
    bad, runs = [], 0
    for name, text, lines, ways in ENDLESS:
        for flags in ways:
            runs += 1
            (work / "FILE").write_text(text)
            with subprocess.Popen([str(BINARY), *flags, "FILE"], cwd=work, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as run:
                stop = threading.Timer(60, run.kill)
                stop.start()
                got = [run.stdout.readline() for _ in range(lines)]
                time.sleep(0.2)  # a run that has ended is seen to have
                running = run.poll() is None
                peak = pathlib.Path(f"/proc/{run.pid}/status")
                grown = re.search(r"VmHWM:\s*(\d+)", peak.read_text()) if running and peak.exists() else None
                stop.cancel()
                run.kill()
            how = f"{name}{' with ' + ' '.join(flags) if flags else ''}"
            if got != [b"%d\n" % (i + 1) for i in range(lines)] or not running:
                bad.append(f"{how}: its output doesn't come out while it runs")
            elif grown and int(grown[1]) > 64 * 1024:
                bad.append(f"{how}: it keeps what it wrote ({grown[1]} kB)")
    return bad, runs


# The lines that name the file with the home directory as `~` (Julia's `contractuser`, #487).
SHOWN = (b"   @ ", "└ @ ".encode())


def named(expected, work, at_home=False):
    """An expectation, which writes the file as FILE, with the path verne must name it by: its
    absolute path, as Julia's `abspath` gives it (#487); and when `HOME` is the work directory, `~/FILE`
    on the stack frame's and the warning's location lines."""
    full = str(work.resolve() / "FILE").encode()
    lines = expected.split(b"\n")
    return b"\n".join(l.replace(b"FILE", b"~/FILE" if at_home and l.startswith(SHOWN) else full) for l in lines)


def expected_run(out_file):
    """A `.out` file's status line, warning lines and output."""
    lines = out_file.read_bytes().split(b"\n")
    status, rest = lines[0], lines[1:]
    warnings = []
    while rest and (rest[0].startswith("┌ Warning".encode()) or rest[0].startswith("└ @ ".encode())):
        warnings.append(rest.pop(0))
    return status, warnings, b"\n".join(rest)


def check_merged(source, work, flags=(), tag=""):
    """A `merged` program's `.merged` file, if it has one, against the binary's two streams in one pipe:
    the number of runs, and what differs."""
    merged = source.with_suffix(".merged")
    if "merged" not in MODES[str(source)] or not merged.exists():
        return 0, []
    if not same(source, run_merged(source, work, flags), named(merged.read_bytes(), work), work):
        return 1, [f"{source.relative_to(ROOT)}{tag}: stdout and stderr in one pipe differ in order"]
    return 1, []


def known_differences(folder=RUN):
    text = (folder / "known_differences.txt").read_text()
    return {l.split("#", 1)[0].strip() for l in text.splitlines() if l.split("#", 1)[0].strip()}


def check_pass(work, flags, tag, bad):
    """Every conformance program through `verne FLAGS FILE`; each difference goes in `bad`, its name
    ending in `tag`. Returns how many runs it checked."""
    known = known_differences()
    checked = 0
    for n, source in enumerate(sorted(SYNTAX.glob("*.jl"))):
        # The first program also through a path that normalizes to FILE's, and with the work
        # directory as `HOME` (#487).
        ways = [("FILE", False)] + ([("./sub/..//FILE", False), ("FILE", True)] if n == 0 else [])
        for given, at_home in ways:
            out, err, code = run(source, work, given, str(work) if at_home else "", flags)
            err = normal(source, err, work)
            checked += 1
            if not same(source, err, named(source.with_suffix(".err").read_bytes(), work, at_home), work) or code != 1:
                how = f"as {given}" + (", at home" if at_home else "")
                bad.append(f"{source.relative_to(ROOT)} ({how}){tag}: stderr or status differs (status {code})")
    known_reports = known_differences(REPORTS)
    for source in sorted(REPORTS.glob("*.jl")):
        rel = str(source.relative_to(ROOT))
        if rel in known_reports:
            continue
        out, err, code = run(source, work, flags=flags)
        err = normal(source, err, work)
        checked += 1
        if not same(source, err, named(source.with_suffix(".err").read_bytes(), work), work) or code != 1:
            bad.append(f"{rel}{tag}: stderr or status differs (status {code})")
        runs, wrong = check_merged(source, work, flags, tag)
        checked += runs
        bad.extend(wrong)
    for source in sorted(RUN.glob("*.jl")):
        rel = str(source.relative_to(ROOT))
        if rel in known or source.name in known:
            continue
        status, warnings, output = expected_run(source.with_suffix(".out"))
        # A program with warnings also with the work directory as `HOME` (#487).
        for at_home in [False] + ([True] if warnings else []):
            out, err, code = run(source, work, "FILE", str(work) if at_home else "", flags)
            out, err = normal(source, out, work), normal(source, err, work)
            checked += 1
            want_err_start = b"".join(named(w, work, at_home) + b"\n" for w in warnings)
            if status != b"ok":
                want_err_start += b"ERROR: LoadError: " + status + b"\n"
            problems = []
            if not same(source, out, named(output, work, at_home), work):
                problems.append("stdout")
            if not starts_like(source, err, want_err_start, work) or (status == b"ok" and not same(source, err, want_err_start, work)):
                problems.append("stderr")
            if (code == 0) != (status == b"ok"):
                problems.append(f"status {code}")
            if problems:
                bad.append(f"{rel}{' (at home)' if at_home else ''}{tag}: {', '.join(problems)} differ")
        if not flags and warnings and "merged" not in MODES[str(source)]:
            bad.append(f"{rel}: warns, but isn't compared `merged`, so the streams' order is untested")
        elif not flags and warnings and not source.with_suffix(".merged").exists():
            bad.append(f"{rel}: warns, but has no .merged file (tests/conformance/regenerate.sh writes it)")
        runs, wrong = check_merged(source, work, flags, tag)
        checked += runs
        bad.extend(wrong)
    return checked


def main():
    if not BINARY.exists():
        sys.exit(f"error: no {BINARY.relative_to(ROOT)}: build //{crate_path('cli')}/verne first")
    read_modes([*sorted(SYNTAX.glob("*.jl")), *sorted(REPORTS.glob("*.jl")), *sorted(RUN.glob("*.jl"))])
    bad, checked = [], 0
    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp)
        (work / "sub").mkdir()
        for flags, tag in PASSES:
            checked += check_pass(work, flags, tag, bad)
        # `--help`: the usage on stdout, nothing on stderr, status 0 (#1566).
        done = subprocess.run([str(BINARY), "--help"], cwd=work, capture_output=True)
        checked += 1
        if not done.stdout.startswith(b"usage: verne ") or done.stderr or done.returncode != 0:
            bad.append(f"verne --help: wrote {done.stdout[:40]!r}, {done.stderr[:40]!r}, status {done.returncode}")
        wrong, runs = endless(work)
        checked += runs
        bad += wrong
    for b in bad:
        print(f"error: {b}", file=sys.stderr)
    print(f"{checked} runs through the binary ({len(PASSES)} passes: {', '.join(' '.join(f) or 'no option' for f, _ in PASSES)}), {len(bad)} differ")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
