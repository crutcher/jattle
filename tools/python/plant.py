#!/usr/bin/env python3
"""Plant bugs safely, and see each one caught (#650).

The command is `bun tools/typescript/src/plant.ts` now (#2116), and its library `tools/typescript/lib/plant.ts`.
This copy stays for `tools/python/mutants.py`, which imports `Planting`, until mutants is ported.
Both write `build/plant.lock` alike, so either one's `--restore` puts back the other's killed run.

A plant is a named set of edits (a file, text that occurs in it exactly once, and its replacement)
and a check: a command that should fail, or print a match of `caught_if`, while the plant is in.
Each plant is put in, checked, and taken out. The files are restored from backups taken first, and
each is compared with its backup byte for byte.

    tools/python/plant.py PLANTS.json                 every plant in the file
    tools/python/plant.py PLANTS.json --only NAME     one of them
    tools/python/plant.py --file F --old TEXT --new TEXT -- CMD ...    one plant, given inline
    tools/python/plant.py --restore                   put back the files of a run that was killed

PLANTS.json:

    {"check": "bazel build //crates/verne/types",       the command, run in the repository's root
     "caught_if": "[1-9][0-9]* differ",           optional: a regex its output must match;
                                                  without it, the command must exit non-zero
     "plants": [{"name": "...", "edits": [{"file": "crates/...", "old": "...", "new": "..."}],
                 "check": "...", "caught_if": "..."}]}       (a plant's own check, optional)

Why a tool: docs/PITFALLS.md records four ways ad-hoc planting went wrong. Backups named by base name
clobbered one another, and `git checkout FILE` dropped work. A restored `.py` ran as the plant
from its bytecode. Two runs at once restored each other's plants into a commit. So:
- **One run at a time:** `build/plant.lock` holds the running tool's pid, and a second run refuses
  while that process is alive.
- **The backups:** the lock also names them, kept by full path in a fresh directory, so that
  `--restore` can put a killed run's files back. SIGINT and SIGTERM restore before exiting; only
  `kill -9` needs `--restore`.
- **After restoring a `.py`,** the tool deletes the `__pycache__` beside it.
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile

from toolkit import ROOT

LOCK = "build/plant.lock"


class PlantError(Exception):
    pass


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def read_lock(root):
    path = pathlib.Path(root) / LOCK
    if not path.exists():
        return None
    return json.loads(path.read_text())


def restore_from(manifest):
    """Copies each backup back over its file; returns the files that still differ."""
    bad = []
    for entry in manifest["files"]:
        f, b = pathlib.Path(entry["file"]), pathlib.Path(entry["backup"])
        shutil.copyfile(b, f)
        if f.read_bytes() != b.read_bytes():
            bad.append(str(f))
        if f.suffix == ".py":
            shutil.rmtree(f.parent / "__pycache__", ignore_errors=True)
    return bad


class Planting:
    """The lock and the backups of one run. Use as a context manager: on leaving it, every file is
    restored and checked, and the lock released."""

    def __init__(self, root, files):
        self.root = pathlib.Path(root)
        self.files = sorted({str((self.root / f).resolve()) for f in files})
        self.lock = self.root / LOCK

    def __enter__(self):
        held = read_lock(self.root)
        if held is not None and alive(held["pid"]) and held["pid"] != os.getpid():
            raise PlantError(f"another planting run (pid {held['pid']}) holds {LOCK}; wait for it, or stop it")
        if held is not None and not alive(held["pid"]):
            bad = restore_from(held)
            if bad:
                raise PlantError(f"a stale {LOCK} could not restore: {bad}")
        backup_dir = pathlib.Path(tempfile.mkdtemp(prefix="plant-"))
        self.manifest = {"pid": os.getpid(), "backups": str(backup_dir), "files": []}
        for i, f in enumerate(self.files):
            b = backup_dir / f"{i}{pathlib.Path(f).suffix}"
            shutil.copyfile(f, b)
            self.manifest["files"].append({"file": f, "backup": str(b)})
        self.lock.parent.mkdir(parents=True, exist_ok=True)
        self.lock.write_text(json.dumps(self.manifest))
        self.old_handlers = {s: signal.signal(s, self._interrupted) for s in (signal.SIGINT, signal.SIGTERM)}
        return self

    def _interrupted(self, signum, frame):
        raise KeyboardInterrupt(f"signal {signum}")

    def restore(self):
        bad = restore_from(self.manifest)
        if bad:
            raise PlantError(f"restored files differ from their backups: {bad}")

    def __exit__(self, *exc):
        restored = False
        try:
            self.restore()
            restored = True
        finally:
            for s, h in self.old_handlers.items():
                signal.signal(s, h)
            self.lock.unlink(missing_ok=True)
            # The backups go once every file is back; a failed restore keeps them for a hand repair.
            if restored and self.manifest.get("backups"):
                shutil.rmtree(self.manifest["backups"], ignore_errors=True)
        return False


def apply(root, edits):
    """Puts a plant's edits in; each `old` must occur exactly once in its file."""
    for e in edits:
        f = pathlib.Path(root) / e["file"]
        text = f.read_text()
        n = text.count(e["old"])
        if n != 1:
            raise PlantError(f"{e['file']}: the text to plant over occurs {n} times, not once: {e['old'][:60]!r}")
        f.write_text(text.replace(e["old"], e["new"]))


def check_all_once(root, plants):
    """Before planting anything: every file exists and every `old` occurs once."""
    for p in plants:
        for e in p["edits"]:
            f = pathlib.Path(root) / e["file"]
            if not f.exists():
                raise PlantError(f"{p['name']}: no file {e['file']}")
            n = f.read_text().count(e["old"])
            if n != 1:
                raise PlantError(f"{p['name']}: {e['file']}: the text occurs {n} times, not once: {e['old'][:60]!r}")


def caught(proc, caught_if):
    out = proc.stdout + proc.stderr
    if caught_if:
        return re.search(caught_if, out) is not None
    return proc.returncode != 0


def run(root, spec, only=None, out=print):
    """Plants each of `spec`'s plants in turn; returns [(name, caught, tail of output)]."""
    plants = [p for p in spec["plants"] if only is None or p["name"] == only]
    if not plants:
        raise PlantError(f"no plant named {only!r}")
    check_all_once(root, plants)
    files = [e["file"] for p in plants for e in p["edits"]]
    results = []
    with Planting(root, files) as planting:
        for p in plants:
            planting.restore()
            apply(root, p["edits"])
            cmd = p.get("check", spec.get("check"))
            proc = subprocess.run(cmd, shell=True, cwd=root, capture_output=True, text=True)
            ok = caught(proc, p.get("caught_if", spec.get("caught_if")))
            tail = "\n".join((proc.stdout + proc.stderr).strip().splitlines()[-3:])
            results.append((p["name"], ok, tail))
            out(f"{'caught  ' if ok else 'SURVIVED'} {p['name']}")
            if not ok:
                out("    " + tail.replace("\n", "\n    "))
    out("restored: every file matches its backup")
    return results


def main(argv=None, root=ROOT):
    argv = sys.argv[1:] if argv is None else list(argv)
    # The check command follows `--`, whole: split it off first, or the optional positional takes
    # its first word.
    cmd = []
    if "--" in argv:
        i = argv.index("--")
        argv, cmd = argv[:i], argv[i + 1:]
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("plants", nargs="?", help="a JSON file of plants")
    ap.epilog = "An inline plant's check command follows `--`: tools/python/plant.py --file F --old A --new B -- CMD ..."
    ap.add_argument("--only", help="only the plant of this name")
    ap.add_argument("--file", help="one plant, inline: the file")
    ap.add_argument("--old", help="the text to plant over (occurring once)")
    ap.add_argument("--new", help="what to put in its place")
    ap.add_argument("--caught-if", help="a regex the check's output must match to count as caught")
    ap.add_argument("--restore", action="store_true", help="put back the files of a killed run")
    a = ap.parse_args(argv)
    try:
        if a.restore:
            held = read_lock(root)
            if held is None:
                print("nothing to restore")
                return 0
            if alive(held["pid"]):
                raise PlantError(f"pid {held['pid']} is still planting")
            bad = restore_from(held)
            if bad:
                raise PlantError(f"still differ: {bad}")
            (pathlib.Path(root) / LOCK).unlink()
            print(f"restored {len(held['files'])} files")
            return 0
        if a.file:
            if not (a.old and a.new is not None and cmd):
                raise PlantError("an inline plant needs --old, --new and -- CMD")
            spec = {"check": " ".join(cmd), "caught_if": a.caught_if,
                    "plants": [{"name": f"{a.file}: {a.old[:40]!r}", "edits": [{"file": a.file, "old": a.old, "new": a.new}]}]}
        elif a.plants:
            spec = json.loads(pathlib.Path(a.plants).read_text())
        else:
            ap.error("give a plants file, an inline plant, or --restore")
        results = run(root, spec, a.only)
        return 0 if all(ok for _, ok, _ in results) else 1
    except PlantError as e:
        print(f"plant: {e}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("plant: interrupted; every file restored", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main())
