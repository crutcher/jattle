"""Shared plumbing for the Python tools (#138): the repository's root, the reference Julia, and Rattle
enums read from source. Each tool imports what it needs (`from toolkit import ROOT`), so a fix here
reaches every copy at once.
"""
import os
import pathlib
import re
import subprocess

# The repository's root.
ROOT = pathlib.Path(__file__).resolve().parent.parent.parent

# The Julia binary to try first: `JULIA` in the environment, or `julia` on the path.
JULIA = os.environ.get("JULIA", "julia")


def reference_julia():
    """The Julia version Verne follows (`tools/reference_julia`)."""
    return (ROOT / "tools" / "reference_julia").read_text().strip()


def reference_flags():
    """The reference profile's command line after `julia` (`tools/reference_julia_flags`: `-O1
    --startup-file=no`, ADR 0008). Every run of the reference Julia takes it; a version check may not."""
    return (ROOT / "tools" / "reference_julia_flags").read_text().split()


_found = None


def find_julia():
    """The Julia binary the tools run. `JULIA` if it is the reference, or names something else on
    purpose (`JULIA=…` in the environment is never overridden); else what the one finder,
    `tools/shell/julia_probe.sh --bindir`, finds: `julia` through juliaup's launcher or in juliaup's
    own directories, for a shell whose PATH has no reference `julia` (#1772). Asked once a process."""
    global _found
    if _found is None:
        _found = JULIA
        if "JULIA" not in os.environ and julia_version(JULIA) != reference_julia():
            try:
                out = subprocess.run([str(ROOT / "tools" / "shell" / "julia_probe.sh"), "--bindir"],
                                     capture_output=True, text=True, timeout=300)
                if out.returncode == 0 and out.stdout.strip():
                    _found = str(pathlib.Path(out.stdout.strip()) / "julia")
            except (OSError, subprocess.TimeoutExpired):
                pass
    return _found


def julia_command(*args, julia=None):
    """The command that runs the reference Julia on `args`, with the profile's flags first."""
    return [julia or find_julia(), *reference_flags(), *args]


def julia_version(julia=None):
    """The version of the Julia that would run, or None if there is none."""
    try:
        out = subprocess.run([julia or find_julia(), "--startup-file=no", "-e", "print(VERSION)"],
                             capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return out.stdout.strip() if out.returncode == 0 else None


def have_reference_julia(julia=None):
    """Whether the Julia that would run is the reference one."""
    return julia_version(julia) == reference_julia()


def require_reference_julia(julia=None):
    """Stop with a clear message unless the Julia that would run is the reference one: a tool that
    compares with Julia means the reference Julia's answers."""
    have = julia_version(julia)
    if have != reference_julia():
        raise SystemExit(f"error: this needs Julia {reference_julia()} (tools/reference_julia), and `{julia or find_julia()}` "
                         + (f"is {have}" if have else "doesn't run")
                         + ": tools/shell/julia_probe.sh --bindir says where it looked; or set JULIA")


def rattle_enum(path, name):
    """The variants of `pub enum NAME { … }` in a Rattle source file, in order, each with its payload's
    parenthesized type (`"(u32)"`) or `""`."""
    text = pathlib.Path(path).read_text()
    m = re.search(r"pub enum " + re.escape(name) + r" \{(.*?)^\}", text, re.S | re.M)
    if not m:
        raise ValueError(f"no `pub enum {name}` in {path}")
    return re.findall(r"^\s*(\w+)(\(\w+\))?,", m.group(1), re.M)


def rattle_variants(path, name):
    """The names of `pub enum NAME`'s variants, in order."""
    return [v for v, _ in rattle_enum(path, name)]


# ---- AnTT, standalone (tools/shell/spec_check.sh's project)

def spec_project():
    """The standalone AnTT project that tools/shell/spec_check.sh sets up: `SPEC_PROJECT`, or build/specdev."""
    return pathlib.Path(os.environ.get("SPEC_PROJECT", str(ROOT / "build" / "specdev")))


def antt_binary():
    """The `antt` that Rattle's build made (`RATTLE`, or ../rattle beside this repository)."""
    rattle = pathlib.Path(os.environ.get("RATTLE", str(ROOT.parent / "rattle")))
    return rattle / "rattle" / "build" / "cargo" / "x86_64-unknown-linux-musl" / "release" / "antt"


class AnttError(Exception):
    pass


def antt_nf(lines, names):
    """Each name's normal form, in the module `lines` make: written as the project's `src/Try.antt`
    and evaluated with `antt nf`. The project is locked meanwhile, so two tools running at once
    queue instead of overwriting each other's `Try.antt`. The lock is flock(2) on `Try.lock`, which
    tools/typescript/lib/antt.ts's anttNf takes too (by /usr/bin/flock), so the two queue together."""
    import fcntl
    project = spec_project()
    env = dict(os.environ, ANTT_CACHE_DIR=str(project / "cache"))
    with open(project / "Try.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        (project / "src" / "Try.antt").write_text("\n".join(lines))
        outs = []
        for name in names:
            out = subprocess.run([str(antt_binary()), "nf", "src/Try.antt", name], cwd=project, env=env,
                                 capture_output=True, text=True)
            if out.returncode != 0:
                raise AnttError(out.stdout + out.stderr)
            outs.append(out.stdout)
        return outs


def first_difference(a, b):
    """Where two sequences first differ (#138): `(i, a[i], b[i])`, with None for a side that has
    ended, or None if they are equal."""
    for i, (x, y) in enumerate(zip(a, b)):
        if x != y:
            return i, x, y
    if len(a) == len(b):
        return None
    i = min(len(a), len(b))
    return i, a[i] if i < len(a) else None, b[i] if i < len(b) else None
