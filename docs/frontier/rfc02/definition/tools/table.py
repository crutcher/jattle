#!/usr/bin/env python3
"""Writes src/Table.antt from table.tsv: the class of every primitive in Names.antt. A `?` after a class is dropped.

    tools/table.py > src/Table.antt
"""
import pathlib

CLASSES = ["bits", "types", "memory", "definitions", "asks", "control", "inert"]
table = pathlib.Path(__file__).resolve().parent.parent / "table.tsv"
lines = table.read_text().splitlines()
head = lines[0].split("\t")
rows = [dict(zip(head, l.split("\t"))) for l in lines[1:]]

print("-- What kind of thing each primitive does. Written by tools/table.py from table.tsv: change that, not this.")
print("from julia.Names use Builtin, Intrinsic, Foreign\n")
print("pub data Class : Type 0 where")
for c in CLASSES + ["unknown"]:
    print(f"  {c} : Class")
for kind, data in [("builtin", "Builtin"), ("intrinsic", "Intrinsic"), ("foreign", "Foreign")]:
    print(f"\npub class_of_{kind} : {data} → Class")
    for r in rows:
        if r["kind"] != kind:
            continue
        c = r["class"].rstrip("?")
        assert c in CLASSES, r
        print(f"class_of_{kind} {data}.{r['name']} = Class.{c}")
    if kind == "foreign":
        print(f"class_of_{kind} ({data}.other _) = Class.unknown")
