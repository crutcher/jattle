#!/usr/bin/env python3
"""Runs programs by `walk --run` and by the `verne` binary, and compares stdout, stderr and the exit status.

  docs/frontier/rfc02/walk/against_verne.py WALK VERNE FILE...

The walker shows a file by its name alone, so `verne`'s path is cut to that before comparing.
"""
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

walk, verne, files = sys.argv[1], sys.argv[2], [Path(f).resolve() for f in sys.argv[3:]]


def one(f):
    a = subprocess.run([walk, "--run", f], capture_output=True, timeout=60)
    b = subprocess.run([verne, "--machine", f], capture_output=True, timeout=60)
    err = b.stderr.replace(str(f).encode(), f.name.encode())
    # Julia's reports also write the home directory as `~`.
    err = err.replace(str(f).replace(str(Path.home()), "~", 1).encode(), f.name.encode())
    return a.stdout == b.stdout and a.returncode == b.returncode and a.stderr == err


with ThreadPoolExecutor(6) as pool:
    results = list(pool.map(one, files))
for f, same in zip(files, results):
    if not same:
        print("differs:", f)
print(f"{len(files)} programs, {results.count(False)} differ")
sys.exit(not all(results))
