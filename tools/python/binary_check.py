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
  0 only for `ok`. With a `.merged` file, what one pipe for both streams gets, up to an `ERROR: ` line,
  is that file: the streams' writes are in Julia's order (#957).
- two programs that never end: what they print comes out while they run, and one that prints for ever
  keeps its memory (#921).
Programs in `run/known_differences.txt` and `reports/known_differences.txt` are skipped, as the
conformance test expects them to differ.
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


def run(source, work, given="FILE", home=""):
    """`verne FILE` on a copy of `source` named FILE, with the path given as `given` and `HOME` as
    `home`: its stdout, stderr and status. An empty `HOME` is no home directory, for Julia too."""
    (work / "FILE").write_bytes(source.read_bytes())
    env = dict(os.environ, HOME=home)
    done = subprocess.run([str(BINARY), given], cwd=work, capture_output=True, env=env)
    return done.stdout, done.stderr, done.returncode


def run_merged(source, work):
    """What `verne FILE` writes with stdout and stderr in one pipe, up to a line of its `ERROR: `."""
    (work / "FILE").write_bytes(source.read_bytes())
    done = subprocess.run([str(BINARY), "FILE"], cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          env=dict(os.environ, HOME=""))
    return (b"\n" + done.stdout).split(b"\nERROR: ", 1)[0][1:] + (b"\n" if b"\nERROR: " in b"\n" + done.stdout else b"")


def endless(work):
    """What is wrong with how verne runs programs that never end: each must write its first line while it
    runs, and one that prints for ever must not grow (its peak, once it has written 40,000 lines)."""
    bad = []
    for name, text, lines in [("a loop after a print", "println(1)\nwhile true\nend\n", 1),
                              ("a loop that prints", "i = 0\nwhile true\n  global i = i + 1\n  println(i)\nend\n", 40000)]:
        (work / "FILE").write_text(text)
        with subprocess.Popen([str(BINARY), "FILE"], cwd=work, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as run:
            stop = threading.Timer(60, run.kill)
            stop.start()
            got = [run.stdout.readline() for _ in range(lines)]
            time.sleep(0.2)  # a run that has ended is seen to have
            running = run.poll() is None
            peak = pathlib.Path(f"/proc/{run.pid}/status")
            grown = re.search(r"VmHWM:\s*(\d+)", peak.read_text()) if running and peak.exists() else None
            stop.cancel()
            run.kill()
        if got != [b"%d\n" % (i + 1) for i in range(lines)] or not running:
            bad.append(f"{name}: its output doesn't come out while it runs")
        elif grown and int(grown[1]) > 64 * 1024:
            bad.append(f"{name}: it keeps what it wrote ({grown[1]} kB)")
    return bad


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


def known_differences(folder=RUN):
    text = (folder / "known_differences.txt").read_text()
    return {l.split("#", 1)[0].strip() for l in text.splitlines() if l.split("#", 1)[0].strip()}


def main():
    if not BINARY.exists():
        sys.exit(f"error: no {BINARY.relative_to(ROOT)}: build //{crate_path('cli')}/verne first")
    known = known_differences()
    bad, checked = [], 0
    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp)
        (work / "sub").mkdir()
        for n, source in enumerate(sorted(SYNTAX.glob("*.jl"))):
            # The first program also through a path that normalizes to FILE's, and with the work
            # directory as `HOME` (#487).
            ways = [("FILE", False)] + ([("./sub/..//FILE", False), ("FILE", True)] if n == 0 else [])
            for given, at_home in ways:
                out, err, code = run(source, work, given, str(work) if at_home else "")
                checked += 1
                if err != named(source.with_suffix(".err").read_bytes(), work, at_home) or code != 1:
                    how = f"as {given}" + (", at home" if at_home else "")
                    bad.append(f"{source.relative_to(ROOT)} ({how}): stderr or status differs (status {code})")
        known_reports = known_differences(REPORTS)
        for source in sorted(REPORTS.glob("*.jl")):
            rel = str(source.relative_to(ROOT))
            if rel in known_reports:
                continue
            out, err, code = run(source, work)
            checked += 1
            if err != named(source.with_suffix(".err").read_bytes(), work) or code != 1:
                bad.append(f"{rel}: stderr or status differs (status {code})")
        for source in sorted(RUN.glob("*.jl")):
            rel = str(source.relative_to(ROOT))
            if rel in known or source.name in known:
                continue
            status, warnings, output = expected_run(source.with_suffix(".out"))
            # A program with warnings also with the work directory as `HOME` (#487).
            for at_home in [False] + ([True] if warnings else []):
                out, err, code = run(source, work, "FILE", str(work) if at_home else "")
                checked += 1
                want_err_start = b"".join(named(w, work, at_home) + b"\n" for w in warnings)
                if status != b"ok":
                    want_err_start += b"ERROR: LoadError: " + status + b"\n"
                problems = []
                if out != output:
                    problems.append("stdout")
                if not err.startswith(want_err_start) or (status == b"ok" and err != want_err_start):
                    problems.append("stderr")
                if (code == 0) != (status == b"ok"):
                    problems.append(f"status {code}")
                if problems:
                    bad.append(f"{rel}{' (at home)' if at_home else ''}: {', '.join(problems)} differ")
            merged = source.with_suffix(".merged")
            if merged.exists():
                checked += 1
                if run_merged(source, work) != named(merged.read_bytes(), work):
                    bad.append(f"{rel}: stdout and stderr in one pipe differ in order")
            elif warnings:
                bad.append(f"{rel}: warns, but has no .merged file (tests/conformance/regenerate.sh writes it)")
        checked += 2
        bad += endless(work)
    for b in bad:
        print(f"error: {b}", file=sys.stderr)
    print(f"{checked} programs through the binary, {len(bad)} differ")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
