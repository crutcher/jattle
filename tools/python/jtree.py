#!/usr/bin/env python3
"""Julia syntax trees as data (#746, #747): the form the tools share, JuliaSyntax's `SyntaxNode`
S-expression, with each leaf's kind when it is known.

    (call-i
      x::Identifier
      +::Identifier
      1::Integer)

A tree is a `Node` (a head, as JuliaSyntax writes it with its flags: `call-i`, `::-i`, `?`) over
children, or a `Leaf` (its text as JuliaSyntax shows it, and its kind or None). The text form is the
one `tests/conformance/tools/tree.jl` writes:
- one node on each line, a child indented two spaces more than its parent;
- an inner node is `(head`, a leaf its text, then `::Kind` when the kind is known;
- each `)` follows the last child of the node it closes.

`one_line` joins the lines with single spaces, as JuliaSyntax shows a tree on one line.

Only the one-node-per-line form is read. A leaf's text can hold spaces and parentheses (`var"a b"`'s
leaf is `a b`), so the one-line form can be ambiguous. Line by line it isn't: indentation gives the
structure, so the number of `)` that close after each line is known, and exactly that many are taken
off its end. A node with no children and a leaf written in parentheses (`(error)`) read alike, as a
`Node` with no children, and write back the same bytes.

    from jtree import Node, Leaf, read, write
    t = read(open("x.tree").read())        # the tree; the diagnostics after it are left alone
    write(t)                               # the same text, one node on each line
"""
import dataclasses
import re

# A leaf's kind, after its text: `::` and a name (`Identifier`, `Integer`, `String`, `Char`, `Float`).
KIND = re.compile(r"^(.*)::([A-Za-z][A-Za-z0-9_]*)$", re.S)


@dataclasses.dataclass(frozen=True)
class Leaf:
    text: str
    kind: str = None


@dataclasses.dataclass(frozen=True)
class Node:
    head: str
    children: tuple = ()


class TreeError(ValueError):
    """Text that isn't a tree in the one-node-per-line form."""


def _leaf_text(leaf):
    return leaf.text if leaf.kind is None else f"{leaf.text}::{leaf.kind}"


def lines(tree, indent=0):
    """The tree's lines, one node on each, the last of each node carrying its closing `)`."""
    pad = "  " * indent
    if isinstance(tree, Leaf):
        return [pad + _leaf_text(tree)]
    out = [pad + "(" + tree.head]
    for child in tree.children:
        out += lines(child, indent + 1)
    out[-1] += ")"
    return out


def write(tree):
    """The tree in the one-node-per-line form, ending in a newline, as `tree.jl` writes it."""
    return "\n".join(lines(tree)) + "\n"


def one_line(tree):
    """The tree on one line, as JuliaSyntax shows it: the lines joined by single spaces."""
    return " ".join(line.strip() for line in lines(tree))


def _depth(line, number):
    stripped = line.lstrip(" ")
    spaces = len(line) - len(stripped)
    if spaces % 2 != 0:
        raise TreeError(f"line {number}: odd indentation ({spaces} spaces)")
    return spaces // 2


def read(text, kinds=None):
    """The tree at the start of `text`, in the one-node-per-line form; lines after it are ignored.

    `kinds`: True reads `::Kind` after each leaf, False reads leaves as written, None (the default)
    takes a kind when a leaf ends in one."""
    rows = text.split("\n")
    if not rows or not rows[0].startswith("("):
        raise TreeError("line 1: a tree starts with `(`")
    # The tree's lines: the root's, then every line indented under it. The root is the only node at
    # depth 0, so the first line back at depth 0 (or an empty one) is past the tree.
    depths = [_depth(rows[0], 1)]
    for i in range(1, len(rows)):
        if not rows[i] or not rows[i].startswith(" "):
            break
        depths.append(_depth(rows[i], i + 1))
    count = len(depths)
    # Build: each line, the closers it carries, then its node.
    stack = [[]]  # the children gathered at each open level
    heads = []
    for i in range(count):
        row = rows[i].lstrip(" ")
        d = depths[i]
        nxt = depths[i + 1] if i + 1 < count else 0
        opens = row.startswith("(")
        closers = (d + 1 if opens else d) - nxt
        if closers < 0:
            raise TreeError(f"line {i + 1}: indentation skips a level")
        if closers > 0:
            if not row.endswith(")" * closers):
                raise TreeError(f"line {i + 1}: expected {closers} closing `)`")
            row = row[: len(row) - closers]
        if opens:
            heads.append(row[1:])
            stack.append([])
        else:
            text_, kind = row, None
            m = KIND.match(row) if kinds is not False else None
            if m:
                text_, kind = m.group(1), m.group(2)
            elif kinds:
                raise TreeError(f"line {i + 1}: a leaf without its kind: {row!r}")
            stack[-1].append(Leaf(text_, kind))
        for _ in range(closers):
            node = Node(heads.pop(), tuple(stack.pop()))
            stack[-1].append(node)
    if len(stack) != 1 or len(stack[0]) != 1 or heads:
        raise TreeError("the tree isn't closed")
    return stack[0][0]


def tree_lines(text):
    """How many lines of `text` the tree at its start takes (the rest are `tree.jl`'s diagnostics)."""
    return len(write(read(text, kinds=False)).splitlines())
