"""difftest.py's generators and operations, a module for each crate (#1768): `GENERATORS`, every
generator by the name operations call it, and `CRATES`, every crate's driver and operations. A new
crate is a module here and a line of MODULES. tools/python/difftest_split.py checks the layout.
"""
import importlib

# The crates, in the order `CRATES` lists them; `common` first.
MODULES = [
    "common",
    "bigfloat",
    "syntax",
    "ast",
    "cli",
    "types",
    "lower",
    "ir",
    "eval",
    "base",
    "bigint",
    "nat",
    "unicode",
]

GENERATORS = {}
CRATES = {}
for _name in MODULES:
    _module = importlib.import_module(f"{__name__}.{_name}")
    for _key, _value in vars(_module).items():
        if not _key.startswith("__") and _key not in ("GENERATORS", "CRATE"):
            globals()[_key] = _value
    GENERATORS.update(_module.GENERATORS)
    if _name != "common":
        CRATES[_name] = _module.CRATE

__all__ = [_key for _key in globals() if not _key.startswith("_")]
