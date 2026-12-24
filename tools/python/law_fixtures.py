#!/usr/bin/env python3
"""Runs a crate's law fixtures (#843): uses of its lemmas that AnTT must accept, and claims it must refuse.

    tools/python/law_fixtures.py CRATE           by hand, from the repository's root; RATTLE=DIR as for spec_check.sh

`bazel/laws.bzl`'s `law_fixtures_test` runs the same with `--antt`, `--lib` and `--crate-dir`.

A fixture is one file, `laws/accept/NAME.antt` or `laws/reject/NAME.antt`, in the format of AnTT's own
(`antt/fixtures/README.md` in the Rattle checkout), with a `why` that is required. It opens with a header:

    -- expect: reject [TypeMismatch] claim      (or: -- expect: accept)
    -- also: [DependsOnUnadmitted] user         (each other declaration that is refused, with its kind)
    -- message: text                            (text that the first claim's errors must hold; optional)
    -- why: what makes the claim false, or what the use shows, on as many comment lines as it takes

An accept fixture passes if every declaration is admitted. A reject fixture passes if just the declarations
that its header names are refused, each with that kind as its first error's. So it fails if a claim is
proved, if it is refused for another reason, and if a mistake elsewhere in the file is refused too.

The files are checked in a project of their own, in a temporary folder. By hand, AnTT's cache is kept in
`build/laws-cache`, so that a rerun is fast. The Bazel test uses no cache. The project mounts AnTT's `std`
and `native`, and the crate's `lemmas/` as `Rattle.CRATE.specs.Lemmas`. A fixture can't import a
lemma module that needs Rattle's core library or its prelude, which AnTT alone doesn't have.
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field

EXPECT = re.compile(r"-- expect: (?:(accept)|reject \[(\w+)\] (\S+))")
ALSO = re.compile(r"\[(\w+)\] (\S+)")
# Kinds that say nothing against a claim (ElabErrorKind in AnTT's crates/antt-elab/src/elab/error.rs, and the
# fixtures' HasHoles): text that wasn't read as meant, such as a misspelled name; a form that AnTT doesn't take;
# a limit; a fault of AnTT's; and a goal left open.
NO_REFUSAL = {"Parse", "Layout", "NoModule", "Scope", "Unsupported", "NotYetSupported",
              "ResourceLimit", "Internal", "HasHoles"}


class HeaderError(Exception):
    pass


@dataclass
class Header:
    expect: str  # "accept" or "reject"
    refused: dict = field(default_factory=dict)  # each declaration that must be refused, with its kind
    claim: str | None = None  # the declaration of the first line
    messages: list = field(default_factory=list)
    why: str = ""


def parse_header(text):
    """The header of a fixture's text. Raises HeaderError if it isn't one, or gives no reason."""
    lines = text.split("\n")
    first = EXPECT.fullmatch(lines[0].rstrip())
    if not first:
        raise HeaderError("line 1 isn't `-- expect: accept` or `-- expect: reject [Kind] name`")
    accept, kind, name = first.groups()
    header = Header("accept" if accept else "reject")

    def refuse(kind, name):
        if kind in NO_REFUSAL:
            raise HeaderError(f"[{kind}] doesn't refuse a claim, so no fixture can expect it")
        if name in header.refused:
            raise HeaderError(f"the header names `{name}` twice")
        header.refused[name] = kind

    if not accept:
        header.claim = name
        refuse(kind, name)
    for i, line in enumerate(lines[1:], 1):
        key, _, value = line.removeprefix("-- ").partition(":")
        value = value.strip()
        if not line.startswith("-- ") or key not in ("also", "message", "why"):
            raise HeaderError(f"line {i + 1} should go on with the header, which has no `-- why:` yet")
        if key == "why":
            reason = [value]
            for more in lines[i + 1:]:
                if not more.startswith("--"):
                    break
                reason.append(more.removeprefix("--").strip())
            header.why = " ".join(reason).strip()
            break
        if accept:
            raise HeaderError(f"`-- {key}:` is only for a reject fixture")
        if key == "message":
            if not value:
                raise HeaderError("`-- message:` has no text")
            header.messages.append(value)
        else:
            also = ALSO.fullmatch(value)
            if not also:
                raise HeaderError(f"line {i + 1} isn't `-- also: [Kind] name`")
            refuse(*also.groups())
    if not header.why:
        raise HeaderError("the header gives no reason: `-- why:` is required")
    return header


def strings(value):
    """Every string in a JSON value."""
    if isinstance(value, str):
        yield value
    elif isinstance(value, (dict, list)):
        for part in value.values() if isinstance(value, dict) else value:
            yield from strings(part)


def refusal(declaration):
    """The kind of a declaration's first error, by AnTT's own names, or None if it was admitted."""
    if declaration["errors"]:
        return declaration["errors"][0]["kind"]
    return {"admitted": None, "unsolved": "Unsolved", "has-holes": "HasHoles"}.get(declaration["status"], declaration["status"])


def said(declaration):
    """What AnTT says first of a refused declaration, on one line."""
    for error in declaration["errors"]:
        return " ".join(str(error.get("summary") or error.get("message") or error.get("finding")).split())[:400]
    return "it left something undetermined"


def judge(header, module):
    """What is wrong with a fixture, given its module's entry in `antt report`: a list of lines, empty if it passes."""
    if module["stopped"]:
        error = module["stopped"]
        return [f"AnTT stopped before the end of the file, so it judged no claim: [{error['kind']}] {error.get('message')}"]
    # The report of a project leaves out the declarations that were admitted. An entry with no name is a line
    # that declares nothing, such as a `use` line.
    outside = [it for it in module["declaration_reports"] if not it["name"]]
    declarations = {it["name"]: it for it in module["declaration_reports"] if it["name"]}
    wrong = [f"there is an error outside any declaration: [{refusal(it)}] {said(it)}" for it in outside]
    if module["counts"]["errors_outside"] and not outside:
        wrong.append("there is an error outside any declaration")
    for name, kind in header.refused.items():
        got = refusal(declarations[name]) if name in declarations else None
        if got is None:
            wrong.append(f"`{name}` should be refused with [{kind}], and was admitted (or the file doesn't declare it)")
        elif got != kind:
            wrong.append(f"`{name}` should be refused with [{kind}], and was with [{got}]: {said(declarations[name])}")
    for name, declaration in declarations.items():
        got = refusal(declaration)
        if got and name not in header.refused:
            wrong.append(f"`{name}` was refused with [{got}], which the header doesn't say: {said(declaration)}")
    if header.claim in declarations:
        told = declarations[header.claim]
        text = [" ".join(it.split()) for it in strings([told["errors"], told["obligations"]])]
        for message in header.messages:
            if not any(" ".join(message.split()) in it for it in text):
                wrong.append(f"no error of `{header.claim}` says `{message}`")
    if header.expect == "accept" and not wrong:
        if not module["counts"]["admitted"]:
            wrong.append("it declares nothing, so it shows nothing")
        elif module["verdict"] != "accepted":
            wrong.append(f"AnTT's verdict is {module['verdict']}")
    return wrong


def fixtures(laws):
    """Each fixture under `laws` as (accept or reject, name, path), and what is wrong with where files are."""
    found, wrong = [], []
    for path in sorted(laws.rglob("*.antt")):
        place = path.relative_to(laws)
        if len(place.parts) != 2 or place.parts[0] not in ("accept", "reject"):
            wrong.append(f"laws/{place}: a fixture is laws/accept/NAME.antt or laws/reject/NAME.antt")
        elif not re.fullmatch(r"[A-Z][A-Za-z0-9]*", path.stem):
            wrong.append(f"laws/{place}: a fixture's name is UpperCamelCase, of letters and digits")
        else:
            found.append((place.parts[0], path.stem, path))
    if not found:
        wrong.append(f"{laws} has no fixture")
    return found, wrong


def lay_out(work, lib, crate, crate_dir, found):
    """Writes the project: the crate's lemmas as the library `Rattle`, and the fixtures as the library `laws`."""
    std = {"std": str(lib), "native": str(lib / "native")}

    def write(path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def project(name, mounts):
        write(work / name / "antt-project.json", json.dumps({"name": name, "mounts": mounts, "native-extensions": ["nat"]}))
        return work / name / "src"

    rattle = project("Rattle", std)
    write(rattle / "Lib.antt", f"pub mod {crate}\n")
    write(rattle / f"{crate}.antt", "pub mod specs\n")
    write(rattle / crate / "specs.antt", "pub mod Lemmas\n")
    specs = rattle / crate / "specs"
    (specs / "Lemmas").mkdir(parents=True)
    shutil.copyfile(crate_dir / "specs" / "Lemmas.antt", specs / "Lemmas.antt")
    for path in (crate_dir / "lemmas").glob("*.antt"):
        shutil.copyfile(path, specs / "Lemmas" / path.name)

    laws = project("laws", {**std, "Rattle": "../Rattle"})
    sides = sorted({side for side, _, _ in found})
    write(laws / "Lib.antt", "".join(f"mod {side}\n" for side in sides))
    for side in sides:
        write(laws / f"{side}.antt", "".join(f"mod {name}\n" for s, name, _ in found if s == side))
    for side, name, path in found:
        write(laws / side / f"{name}.antt", path.read_text())
    return laws


def check(antt, src, jobs, cache=None):
    """`antt report` on the fixtures, as data. It trusts what the folder `cache` holds, if one is given."""
    flags = [] if cache else ["--no-cache"]
    env = dict(os.environ, ANTT_CACHE_DIR=str(cache)) if cache else None
    ran = subprocess.run([str(antt), "report", *flags, "-j", str(jobs), str(src)], capture_output=True, text=True, env=env)
    try:
        return json.loads(ran.stdout)
    except ValueError:
        raise SystemExit(f"error: `antt report` gave no report (exit {ran.returncode}):\n{ran.stdout[-2000:]}{ran.stderr[-2000:]}")


def run(antt, lib, crate, crate_dir, jobs=4, cache=None, out=print):
    """Checks the fixtures of the crate at `crate_dir`. Returns how many things are wrong."""
    found, wrong = fixtures(crate_dir / "laws")
    headers = {}
    for side, name, path in found:
        try:
            headers[side, name] = header = parse_header(path.read_text())
            if header.expect != side:
                raise HeaderError(f"the header says {header.expect}, and the file is in laws/{side}")
        except HeaderError as error:
            headers.pop((side, name), None)
            wrong.append(f"laws/{side}/{name}.antt: {error}")
    if found:
        with tempfile.TemporaryDirectory() as work:
            report = check(antt, lay_out(pathlib.Path(work), lib, crate, crate_dir, found), jobs, cache)
        modules = {it["name"]: it for it in report["modules"]}
        if report["caught"]:
            wrong.append(f"AnTT caught a fault of its own: {report['caught'][0].get('what')}")
        for name, module in modules.items():
            if module["library"] != "laws" and module["verdict"] != "accepted":
                wrong.append(f"{name}, which a fixture imports, isn't accepted by AnTT alone ({module['verdict']})")
        for (side, name), header in headers.items():
            module = modules.get(f"laws.{side}.{name}")
            told = judge(header, module) if module else ["AnTT didn't check it"]
            out(f"{'FAIL' if told else 'ok  '} laws/{side}/{name}.antt")
            wrong += [f"laws/{side}/{name}.antt: {it}" for it in told]
    for it in wrong:
        out(f"error: {it}")
    out(f"{len(found)} fixtures, {len(wrong)} errors")
    return len(wrong)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("crate")
    parser.add_argument("--antt", type=pathlib.Path, help="the antt program")
    parser.add_argument("--lib", type=pathlib.Path, help="AnTT's lib/, which holds std and native")
    parser.add_argument("--crate-dir", type=pathlib.Path, help="the crate's folder")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    cache = None
    if not (args.antt and args.lib and args.crate_dir):
        # By hand: the repository's own files. Bazel's sandbox has neither of these modules.
        from crate_dirs import crate_dirs
        from toolkit import ROOT, antt_binary
        args.antt = args.antt or antt_binary()
        args.lib = args.lib or pathlib.Path(os.environ.get("RATTLE", ROOT.parent / "rattle")) / "antt" / "lib"
        args.crate_dir = args.crate_dir or ROOT / crate_dirs()[args.crate]
        cache = ROOT / "build" / "laws-cache"
        cache.mkdir(parents=True, exist_ok=True)
    return 1 if run(args.antt.absolute(), args.lib.absolute(), args.crate, args.crate_dir, args.jobs, cache) else 0


if __name__ == "__main__":
    sys.exit(main())
