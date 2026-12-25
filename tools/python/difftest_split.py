#!/usr/bin/env python3
"""Keeps difftest.py's generators in one module per crate (#1768), and moves a change made to the old
single file over to them.

    tools/python/difftest_split.py check
        the layout holds: each crate's module uses only its own names and common's, each table has one
        entry a line, and no name is defined twice. Run by difftest_test.py.
    tools/python/difftest_split.py port BASE HEAD
        BASE and HEAD are two versions of the old single-file difftest.py (a pull request's merge base
        and its head: `git show COMMIT:tools/python/difftest.py > FILE`). Every change from BASE to HEAD
        is made to the modules in this checkout: a new function goes to the module of the one crate
        whose operations reach it (common if several do, difftest.py if none), a changed one is merged
        where it now lives, a new generator name or operation becomes a line of its crate's table. A
        change that doesn't merge is left with conflict markers, and named.
    tools/python/difftest_split.py split FILE
        FILE, the old single-file difftest.py, as the modules: writes difftest_gens/ and difftest.py.
        How the layout was first made; `port` is for everything after.

**The layout.** `tools/python/difftest_gens/NAME.py` holds what only crate NAME's operations reach: its
generators and their helpers, then `GENERATORS` (generator names to functions) and `CRATE` (its driver
and operations), each entry on a line of its own. `common.py` holds what more than one crate reaches.
`difftest.py` keeps the choice streams and the runners (the engine is `tools/typescript/src/difftest.ts`, #1948), and
whatever no crate's operations reach. So two layers that add a
generator for two crates touch two files, and two that add one for one crate each add lines.

**Where an item goes** is decided by reach, not by hand: from a crate's `CRATE` entry (the generator
names in its operations, and any name it mentions), through every name a function or a constant uses.
"""
import ast
import pathlib
import subprocess
import sys
import tempfile
import textwrap

HERE = pathlib.Path(__file__).resolve().parent
PACKAGE = "difftest_gens"
COMMON = "common"
ENGINE = "difftest"
TABLES = ("GENERATORS", "CRATES", "CRATE")


class Item:
    """A top-level statement with the comments and blank lines above it."""

    def __init__(self, node, text):
        self.node = node
        self.text = text
        self.names = defined(node)
        self.uses = {n.id for n in ast.walk(node) if isinstance(n, ast.Name)}

    @property
    def name(self):
        return self.names[0] if self.names else None

    @property
    def is_import(self):
        return isinstance(self.node, (ast.Import, ast.ImportFrom))


def defined(node):
    """The names a top-level statement defines."""
    if isinstance(node, (ast.FunctionDef, ast.ClassDef)):
        return [node.name]
    if isinstance(node, ast.Assign):
        out = []
        for target in node.targets:
            out += [n.id for n in ast.walk(target) if isinstance(n, ast.Name)]
        return out
    if isinstance(node, (ast.Import, ast.ImportFrom)):
        return [(a.asname or a.name).split(".")[0] for a in node.names]
    return []


def items_of(text):
    """`text`'s top-level statements, each with the lines above it since the last one's end."""
    lines = text.splitlines(keepends=True)
    out = []
    at = 0
    for node in ast.parse(text).body:
        out.append(Item(node, "".join(lines[at:node.end_lineno])))
        at = node.end_lineno
    return out, "".join(lines[at:])


def table(items, name):
    """The dict assigned to `name` at the top level, as its AST node; None if there is none."""
    for item in items:
        if item.names == [name] and isinstance(item.node.value, ast.Dict):
            return item.node.value
    return None


def entries(text, node):
    """A dict's entries, key to the source of its value."""
    return {key.value: ast.get_source_segment(text, value) for key, value in zip(node.keys, node.values)}


class Old:
    """The old single file, read: its items, its two tables, and where each item would live."""

    def __init__(self, text):
        self.text = text
        self.items, self.tail = items_of(text)
        self.generators = entries(text, table(self.items, "GENERATORS"))
        crates = table(self.items, "CRATES")
        self.crates = {key.value: value for key, value in zip(crates.keys, crates.values)}
        self.by_name = {name: item for item in self.items for name in item.names}
        self.reach = {}
        self.key_users = {key: set() for key in self.generators}
        def names(source):
            return {m.id for m in ast.walk(ast.parse(source)) if isinstance(m, ast.Name)}

        starts = []
        for crate, node in self.crates.items():
            roots = {n.id for n in ast.walk(node) if isinstance(n, ast.Name)}
            for n in ast.walk(node):
                if isinstance(n, ast.Constant) and isinstance(n.value, str) and n.value in self.generators:
                    self.key_users[n.value].add(crate)
                    roots |= names(self.generators[n.value])
            starts.append((crate, roots))
        # A generator name no operation uses stays in GENERATORS, which is common's then: so is its function.
        unused = set().union(*[names(value) for key, value in self.generators.items() if not self.key_users[key]])
        starts += [("(no crate, 1)", unused), ("(no crate, 2)", unused)]
        for crate, roots in starts:
            todo = [name for name in roots if name in self.by_name]
            while todo:
                name = todo.pop()
                item = self.by_name[name]
                if item.is_import or item.name in TABLES or crate in self.reach.setdefault(id(item), set()):
                    continue
                self.reach[id(item)].add(crate)
                todo += [use for use in item.uses if use in self.by_name]

    def home(self, item):
        """The module an item belongs in: a crate's, common, or the engine (difftest.py)."""
        crates = self.reach.get(id(item), set())
        return ENGINE if not crates else next(iter(crates)) if len(crates) == 1 else COMMON

    def key_home(self, key):
        users = self.key_users[key]
        return next(iter(users)) if len(users) == 1 else COMMON

    def crate_text(self, crate):
        """A crate's entry of CRATES, as its module's `CRATE = {…}` has it."""
        return textwrap.dedent("    " + ast.get_source_segment(self.text, self.crates[crate]))


def imports_for(body, imports):
    """The import lines of `imports` that `body` uses."""
    used = {n.id for n in ast.walk(ast.parse(body)) if isinstance(n, ast.Name)}
    out = []
    for item in imports:
        if isinstance(item.node, ast.ImportFrom):
            names = [a for a in item.node.names if (a.asname or a.name) in used]
            if names:
                out.append(f"from {item.node.module} import {', '.join(a.name for a in names)}\n")
        else:
            out += [f"import {a.name}\n" for a in item.node.names if a.name.split(".")[0] in used]
    return "".join(out)


def table_text(name, rows):
    return f"{name} = {{\n" + "".join(f"    {key!r}: {value},\n".replace("'", '"') for key, value in rows) + "}\n"


HEADS = {
    COMMON: '"""What more than one crate\'s operations use, for tools/python/difftest.py (#1768): choices, operands,\nprogram generators. A name only one crate reaches belongs in that crate\'s module\n(tools/python/difftest_split.py decides, and checks).\n"""\n',
    None: '"""{crate}\'s generators and operations for tools/python/difftest.py (#1768). What other crates use too is in\ncommon.py. `GENERATORS` and `CRATE` have one entry a line, so that two layers\' additions merge.\n"""\n',
}
INIT = '''"""difftest.py's generators and operations, a module for each crate (#1768): `GENERATORS`, every
generator by the name operations call it, and `CRATES`, every crate's driver and operations. A new
crate is a module here and a line of MODULES. tools/python/difftest_split.py checks the layout.
"""
import importlib

# The crates, in the order `CRATES` lists them; `common` first.
MODULES = [
{modules}]

GENERATORS = {{}}
CRATES = {{}}
for _name in MODULES:
    _module = importlib.import_module(f"{{__name__}}.{{_name}}")
    for _key, _value in vars(_module).items():
        if not _key.startswith("__") and _key not in ("GENERATORS", "CRATE"):
            globals()[_key] = _value
    GENERATORS.update(_module.GENERATORS)
    if _name != "common":
        CRATES[_name] = _module.CRATE

__all__ = [_key for _key in globals() if not _key.startswith("_")]
'''
ALL = '\n# Every name here, for the crates\' modules (`from difftest_gens.common import *`).\n__all__ = [_name for _name in dir() if not _name.startswith("__")]\n'


def split(text):
    """The old single file as the layout: a path (under tools/python) to its content."""
    old = Old(text)
    imports = [item for item in old.items if item.is_import]
    bodies = {name: [] for name in [COMMON, *old.crates, ENGINE]}
    for item in old.items:
        if not item.is_import and item.name not in TABLES and item is not old.items[0]:
            bodies[old.home(item)].append(item.text)
    files = {}
    for name in [COMMON, *old.crates]:
        body = "".join(bodies[name]).strip("\n") + "\n"
        rows = [(key, value) for key, value in old.generators.items() if old.key_home(key) == name]
        tables = "\n\n" + table_text("GENERATORS", rows)
        if name != COMMON:
            tables += "\n" + "CRATE = " + old.crate_text(name) + "\n"
        head = HEADS[COMMON] if name == COMMON else HEADS[None].format(crate=name)
        star = "" if name == COMMON else f"from {PACKAGE}.{COMMON} import *  # noqa: F401,F403\n"
        content = head + imports_for(body + tables, imports) + star + "\n\n" + body + tables + (ALL if name == COMMON else "")
        files[f"{PACKAGE}/{name}.py"] = content
    files[f"{PACKAGE}/__init__.py"] = INIT.format(modules="".join(f'    "{name}",\n' for name in [COMMON, *old.crates]))
    engine = "".join(bodies[ENGINE])
    docstring = old.items[0].text if isinstance(old.items[0].node, ast.Expr) else ""
    header = "".join(item.text for item in imports)
    star = f"from {PACKAGE} import *  # noqa: F401,F403\nfrom {PACKAGE} import CRATES, GENERATORS  # noqa: F401\n\n"
    files["difftest.py"] = docstring + header + star + engine + old.tail
    return files


def write(root, files):
    for path, content in files.items():
        (pathlib.Path(root) / path).parent.mkdir(exist_ok=True)
        (pathlib.Path(root) / path).write_text(content)
    return list(files)


# ---- The layout as it is in this checkout

class Layout:
    def __init__(self, root=HERE):
        self.root = pathlib.Path(root)
        self.files = {ENGINE: self.root / "difftest.py"}
        for path in sorted((self.root / PACKAGE).glob("*.py")):
            if path.name != "__init__.py":
                self.files[path.stem] = path
        self.text = {name: path.read_text() for name, path in self.files.items()}
        self.marked = []

    def typescript(self):
        """The crates whose generators are TypeScript's now, with no Python module (#1971): {crate: its
        module's path, from the repository's root}."""
        ts = self.root.parent / "typescript" / "lib" / PACKAGE
        return {p.stem: f"tools/typescript/lib/{PACKAGE}/{p.name}" for p in sorted(ts.glob("*.ts"))
                if p.stem not in self.files and p.stem not in ("common", "index")}

    def items(self, module):
        return items_of(self.text[module])

    def where(self, name):
        """The module that defines `name`, and its item there."""
        for module in self.files:
            for item in self.items(module)[0]:
                if name in item.names and not item.is_import and item.name not in TABLES:
                    return module, item
        return None, None

    def replace(self, module, old, new):
        assert self.text[module].count(old) == 1, f"{module}: not one place for {old[:60]!r}"
        self.text[module] = self.text[module].replace(old, new)

    def insert(self, module, text, after):
        """Puts an item after the item `after` defines, or above the module's tables (the engine: above
        its first function)."""
        items, _ = self.items(module)
        anchor = None
        for item in items:
            if after and after in item.names:
                anchor = item
        if anchor is not None:
            self.replace(module, anchor.text, anchor.text + text)
            return
        first = next(item for item in items if (item.name in TABLES if module != ENGINE else isinstance(item.node, ast.FunctionDef)))
        self.replace(module, first.text, text + first.text)

    def row(self, module, name, key, value):
        """Adds, changes or (value None) removes a line of a module's table."""
        item = next(item for item in self.items(module)[0] if item.names == [name])
        rows = entries(item.text, ast.parse(item.text).body[0].value)
        if value is None:
            rows.pop(key, None)
        else:
            rows[key] = value
        lead = item.text[:item.text.index(f"{name} = ")]
        self.replace(module, item.text, lead + table_text(name, rows.items()))

    def crate(self, module):
        item = next(item for item in self.items(module)[0] if item.names == ["CRATE"])
        return item.text[item.text.index("CRATE = ") + len("CRATE = "):]

    def mark(self, module, old, new):
        """A replacement that holds conflict markers: made at the end, since the module no longer reads
        as Python with it."""
        self.marked.append((module, old, new))

    def write(self):
        for module, old, new in self.marked:
            self.replace(module, old, new)
        self.marked = []
        for name, path in self.files.items():
            if path.read_text() != self.text[name]:
                path.write_text(self.text[name])


def merge3(ours, base, theirs):
    """git's three-way merge of three texts: the result, and whether it left a conflict."""
    with tempfile.TemporaryDirectory() as folder:
        paths = []
        for name, text in (("ours", ours), ("base", base), ("theirs", theirs)):
            paths.append(pathlib.Path(folder) / name)
            paths[-1].write_text(text)
        run = subprocess.run(["git", "merge-file", "-p", "--diff3", *map(str, paths)], capture_output=True, text=True)
        return run.stdout, run.returncode != 0


def check(layout):
    """What is wrong with the layout, a line each."""
    problems = []
    homes = {}
    for module in layout.files:
        for item in layout.items(module)[0]:
            for name in item.names:
                if not item.is_import and name not in TABLES:
                    if name in homes:
                        problems.append(f"`{name}` is defined in {homes[name]} and in {module}")
                    homes[name] = module
    for module in layout.files:
        if module in (ENGINE, COMMON):
            continue
        for item in layout.items(module)[0]:
            for use in sorted(item.uses):
                if homes.get(use, module) not in (module, COMMON):
                    problems.append(f"{module}.py: `{item.name}` uses `{use}`, which is in {homes[use]}: a name two crates use belongs in common.py")
        for name in ("GENERATORS", "CRATE"):
            node = table(layout.items(module)[0], name)
            if node is None:
                problems.append(f"{module}.py has no {name}")
                continue
            ops = next((v for k, v in zip(node.keys, node.values) if k.value == "ops"), None)
            rows = node.keys if name == "GENERATORS" else ops.keys if isinstance(ops, ast.Dict) else []
            lines = [key.lineno for key in rows]
            if len(set(lines)) != len(lines):
                problems.append(f"{module}.py: {name} has two entries on one line; write one a line")
    for item in layout.items(COMMON)[0]:
        for use in sorted(item.uses):
            if homes.get(use, COMMON) != COMMON:
                problems.append(f"common.py: `{item.name}` uses `{use}`, which is in {homes[use]}")
    return problems


def settle(layout, log):
    """Moves to common each item that a module other than its own now uses, until the layout holds."""
    for _ in range(200):
        moved = False
        homes = {name: module for module in layout.files for item in layout.items(module)[0] for name in item.names
                 if not item.is_import and name not in TABLES}
        for module in layout.files:
            if module == ENGINE:
                continue
            for item in layout.items(module)[0]:
                for use in sorted(item.uses):
                    home = homes.get(use, module)
                    if home not in (module, COMMON) and not moved:
                        _, moving = layout.where(use)
                        layout.replace(home, moving.text, "")
                        layout.insert(COMMON, moving.text, None)
                        log.append(f"moved `{use}` from {home} to common: {module} uses it now")
                        moved = True
        if not moved:
            return


def port(layout, base_text, head_text):
    """Makes the change from one old single file to another in the layout. Returns what it did, a line
    each, and the conflicts."""
    base, head = Old(base_text), Old(head_text)
    log, conflicts = [], []
    previous = None
    ts = layout.typescript()
    told = set()

    def to_typescript(crate, what):
        """A change for a crate whose generators are TypeScript's now (#1971): left for a hand port,
        never put in common.py (B42: #2131's `exp` generator went there, for bigfloat)."""
        conflicts.append(f"{what}, for `{crate}`, whose generators are TypeScript's now: port it by hand to "
                         f"{ts[crate]} (and regenerate its seed-1 cases)")
        told.add(crate)

    for item in head.items:
        if item.is_import or item.name in TABLES or item.name is None:
            if item.is_import and item.text.strip() not in base_text:
                conflicts.append(f"a new import, `{item.text.strip()}`: add it by hand to the modules that need it")
            continue
        before = base.by_name.get(item.name)
        module, mine = layout.where(item.name)
        if before is None and mine is None:
            home = head.home(item)
            if home in ts:
                to_typescript(home, f"`{item.name}` is new")
                previous = item.name
                continue
            if home not in layout.files:
                home = COMMON
            layout.insert(home, item.text, previous if layout.where(previous)[0] == home else None)
            log.append(f"added `{item.name}` to {home}")
        elif mine is not None and mine.text.strip() == item.text.strip():
            pass  # Already as the change has it: a layer below it merged first.
        elif before is None:
            conflicts.append(f"`{item.name}` is new in the change and already in {module}: compare them by hand")
        elif before.text.strip() != item.text.strip():
            if mine is None:
                conflicts.append(f"`{item.name}` is changed, and no module has it now")
            else:
                merged, conflict = merge3(mine.text, before.text, item.text)
                if merged != mine.text:
                    (layout.mark if conflict else layout.replace)(module, mine.text, merged)
                    log.append(f"changed `{item.name}` in {module}")
                if conflict:
                    conflicts.append(f"`{item.name}` in {module}: both sides changed it; markers left")
        previous = item.name
    for name, before in base.by_name.items():
        if name not in head.by_name and not before.is_import and name not in TABLES:
            module, mine = layout.where(name)
            if mine is not None and mine.text.strip() == before.text.strip():
                layout.replace(module, mine.text, "")
                log.append(f"removed `{name}` from {module}")
            elif mine is not None:
                conflicts.append(f"`{name}` is removed by the change and has changed in {module}")
    for key in sorted(set(base.generators) | set(head.generators)):
        was, now = base.generators.get(key), head.generators.get(key)
        if was == now:
            continue
        home = head.key_home(key) if now is not None else None
        if home in ts:
            to_typescript(home, f"GENERATORS[{key!r}] is changed")
            continue
        if home in layout.files and entries(layout.text[home], table(layout.items(home)[0], "GENERATORS")).get(key) == now:
            continue
        for module in layout.files:
            if module != ENGINE and key in entries(layout.text[module], table(layout.items(module)[0], "GENERATORS")) and module != home:
                layout.row(module, "GENERATORS", key, None)
        if now is not None:
            layout.row(home if home in layout.files else COMMON, "GENERATORS", key, now)
        log.append(f"GENERATORS[{key!r}]: {'removed' if now is None else 'set in ' + home}")
    for crate in head.crates:
        if crate in ts:
            if crate in base.crates and base.crate_text(crate) == head.crate_text(crate):
                continue
            to_typescript(crate, "its CRATE is changed")
            continue
        if crate not in layout.files:
            conflicts.append(f"`{crate}` is a new crate: make {PACKAGE}/{crate}.py with its CRATE (see another), and add it to MODULES")
            continue
        was = base.crate_text(crate) + "\n" if crate in base.crates else ""
        now = head.crate_text(crate) + "\n"
        if was != now:
            mine = layout.crate(crate)
            merged, conflict = merge3(mine, was, now)
            if merged != mine:
                (layout.mark if conflict else layout.replace)(crate, "CRATE = " + mine, "CRATE = " + merged)
                log.append(f"changed {crate}'s CRATE")
            if conflict:
                conflicts.append(f"{crate}'s CRATE: both sides changed one place; markers left")
    # A generator name that a second crate uses now is common's.
    for key, now in head.generators.items():
        home = head.key_home(key)
        for module in layout.files:
            if module not in (ENGINE, home) and key in entries(layout.text[module], table(layout.items(module)[0], "GENERATORS")):
                if home == COMMON and base.generators.get(key) == now:
                    layout.row(module, "GENERATORS", key, None)
                    layout.row(home, "GENERATORS", key, now)
                    log.append(f"GENERATORS[{key!r}] moved from {module} to {home}")
    if not conflicts:
        settle(layout, log)
    return log, conflicts


def main(argv):
    if argv[:1] == ["check"] and len(argv) == 1:
        problems = check(Layout())
        for problem in problems:
            print(f"error: {problem}", file=sys.stderr)
        return 1 if problems else 0
    if argv[:1] == ["split"] and len(argv) == 2:
        for path in write(HERE, split(pathlib.Path(argv[1]).read_text())):
            print(f"wrote tools/python/{path}")
        return 0
    if argv[:1] == ["port"] and len(argv) == 3:
        layout = Layout()
        log, conflicts = port(layout, pathlib.Path(argv[1]).read_text(), pathlib.Path(argv[2]).read_text())
        layout.write()
        for line in log:
            print(line)
        for line in conflicts:
            print(f"by hand: {line}", file=sys.stderr)
        problems = [] if conflicts else check(Layout())
        for problem in problems:
            print(f"error: {problem}", file=sys.stderr)
        return 1 if conflicts or problems else 0
    print(__doc__.split("\n\n")[1], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
