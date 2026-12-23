#!/usr/bin/env python3
"""Sorts the call-order differences that `probes/lower_base.jl` records.

    python3 lower_base_order.py RECORDS [--show]

The two lowerers call different helpers to define things. With those left out, a body whose calls are the same in the
same order is `same`; the same calls in another order is `reordered`; and anything else names what only one has.
"""
import collections
import re
import sys

HELPERS = set(
    """:define_method :TypeEqOf :value :? :getproperty :_structtype :_setsuper! :_typebody! :_eval_import :_eval_using
    :eval :new :QuoteNode :identity Any Symbol :GeneratedFunctionStub :fieldtype :nothing :latestworld""".split()
)


def calls(text):
    return [x for x in re.findall(r":?[^\s,\[\]()]+|:\([^)]*\)", text) if x not in HELPERS]


def main():
    text = open(sys.argv[1], encoding="utf-8").read()
    kinds = collections.defaultdict(list)
    for record in re.split(r"\n(?=[A-Z]+ )", text):
        if not record.startswith("SEQDIFF"):
            continue
        m = re.search(r"\n   FL (.*)\n   JL (.*)", record, re.S)
        flisp, julia = calls(m.group(1)), calls(m.group(2))
        if flisp == julia:
            kind = "same"
        elif sorted(flisp) == sorted(julia):
            kind = "reordered"
        else:
            kind = "one has more"
        kinds[kind].append(record.split("\n")[0])
    for kind, where in sorted(kinds.items(), key=lambda kv: -len(kv[1])):
        print(len(where), kind)
        if "--show" in sys.argv and kind != "same":
            print("".join(f"    {w}\n" for w in where), end="")


main()
