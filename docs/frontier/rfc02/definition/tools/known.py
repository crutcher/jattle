#!/usr/bin/env python3
"""Writes src/Known.antt from tools/known.txt: the declarations that the step itself names. An image has to begin with them, in this order."""
import re
names = [l.strip() for l in open("tools/known.txt") if l.strip()]
WITH_PARAMS = {"Tuple", "Ptr", "GenericMemory", "GenericMemoryRef", "Core.AddrSpace", "Array", "NamedTuple", "Pair", "Core.OpaqueClosure"}
print("-- The declarations that the step itself names, by their numbers. Written by tools/known.py: an image begins with these, in this order.")
print("from Prim.Native.Nat use ℕ")
print("from julia.State use Ty, empty, named\n")
for i, n in enumerate(names):
    short = n.replace("Core.", "")
    if n in WITH_PARAMS:
        print(f"abbrev pub {short}′ : ℕ\n{short}′ = {i}\n")
    else:
        print(f"abbrev pub {short} : Ty\n{short} = named {i} empty\n")
print(f"-- how many there are\nabbrev pub KNOWN : ℕ\nKNOWN = {len(names)}")
