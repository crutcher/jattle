#!/usr/bin/env python3
"""Compares three unproved binaries on the conformance programs, on both evaluators: B1's (`spike/rfc02-b1`),
this branch's, and this branch's with every uncaught exception sent through its value and back.
`python3 docs/frontier/reviews/02/b4/roundtrip.py` from the repository's root, on a clean tree."""
import collections
import concurrent.futures
import pathlib
import shutil
import subprocess
import tempfile

FILE = pathlib.Path("crates/verne/eval/src/eval_ir.rt")
BUILT = "bazel-bin/crates/verne/cli/verne/verne_unproved"
OLD = """        Exception::Raised(v) => v,
        other => return other,
    };
    if let Value::Instance"""
# An exception whose type the store doesn't have is left alone; a `MethodError` without a value is seen.
NEW = """        Exception::Raised(v) => v,
        other => match reify(other.clone(), p.defs.world, p) {
            Some(v) => v,
            None => return match other {
                Exception::MethodError(_, _) => Exception::Unsupported,
                Exception::MethodCandidates(_, _, _) => Exception::Unsupported,
                Exception::MethodAmbiguity(_, _, _) => Exception::Unsupported,
                other => other,
            },
        },
    };
    if let Value::Instance"""
FOLDERS = ["run", "reports", "unsupported", "syntax_errors"]


def build(name, out):
    subprocess.run(["nice", "-n", "19", "bazel", "build", "//crates/verne/cli/verne:verne_unproved"], check=True, capture_output=True)
    shutil.copy(BUILT, out / name)
    (out / name).chmod(0o755)


def run(binary, options, program):
    r = subprocess.run([binary, *options, program], capture_output=True, timeout=60)
    return r.returncode, r.stdout, r.stderr


assert not subprocess.run(["git", "status", "--porcelain", "crates"], capture_output=True, text=True).stdout, "commit first"
out = pathlib.Path(tempfile.mkdtemp())
clean = FILE.read_text()
try:
    subprocess.run(["git", "checkout", "-q", "spike/rfc02-b1", "--", "crates"], check=True)
    build("b1", out)
finally:
    subprocess.run(["git", "checkout", "-q", "HEAD", "--", "crates"], check=True)
build("b4", out)
try:
    assert clean.count(OLD) == 1
    FILE.write_text(clean.replace(OLD, NEW))
    build("through", out)
finally:
    FILE.write_text(clean)

programs = sorted(str(p) for d in FOLDERS for p in pathlib.Path("tests/conformance", d).rglob("*.jl"))
runs = [(p, o) for p in programs for o in ([], ["--machine"])]
with concurrent.futures.ThreadPoolExecutor(6) as pool:
    results = {b: list(pool.map(lambda r: run(out / b, r[1], r[0]), runs)) for b in ("b1", "b4", "through")}
kinds = collections.Counter()
for r in results["b1"]:
    for line in r[2].decode(errors="replace").splitlines():
        if line.startswith("ERROR: LoadError: "):
            kinds[line[18:].split(":")[0].split(" ")[0]] += 1
for b in ("b4", "through"):
    differ = [runs[i] for i, r in enumerate(results["b1"]) if r != results[b][i]]
    print(f"{b}: {len(runs)} runs, {len(differ)} differ from b1", *(f"\n  {p} {' '.join(o)}" for p, o in differ[:20]))
between = sum(results["b4"][i] != results["b4"][i + 1] for i in range(0, len(runs), 2))
print(f"b4: {between} of {len(programs)} programs differ between the evaluators")
print("uncaught, by the first word:", dict(kinds.most_common()))
shutil.rmtree(out)
