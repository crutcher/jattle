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

A generator builds its trees from templates (#749), S-expressions with holes, and prints them:

    template("(call-i ?a + ?b)").fill(a="x", b="1")      # (call-i x + 1)
    template("(? ?c:Bool ?a:Int ?b:Int)").fill(make)     # each hole from make(sort), left to right
    source(t, draw)                                      # as Julia source, its layout drawn
"""
import dataclasses
import decimal
import functools
import math
import re
import unicodedata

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


# ---- Printing trees as source (#748)
#
# `source(tree, draw)` writes Julia source that JuliaSyntax parses back to `tree` (a tree that isn't a
# `toplevel` reads back as the one statement of one), or raises `PrintError`. Parentheses around
# an expression don't appear in a tree, so the printer adds them where precedence needs them and,
# with `draw`, now and then where it doesn't. So do spaces around an infix operator. A few choices do
# show in the tree and belong to it, not to the layout: `;` between statements (`toplevel-;`), a
# tuple's parentheses (`tuple-p`), the short form of a function (`function-=`), and `-1` (a literal)
# against `-(1)` (`call-pre`).

# Julia's binary operators by precedence, lowest first (JuliaSyntax's PREC_* order), with right
# associativity marked. `+`, `*`, `++` and `:` chain into one call (`(call-i a + b c)`).
_LEVELS = [
    (("<|",), True),
    (("|>",), False),
    ((":",), False),
    (("+", "-", "|", "⊻", "++"), False),
    (("*", "/", "÷", "%", "&", "\\"), False),
    (("//",), False),
    (("<<", ">>", ">>>"), False),
    (("^",), True),
]
PREC = {}
RIGHT = set()
for _n, (_ops, _right) in enumerate(_LEVELS):
    for _op in _ops:
        PREC[_op] = 20 + 2 * _n
        if _right:
            RIGHT.add(_op)
NARY = {"+", "*", "++", ":"}
COMPARISON = {"==", "!=", "≠", "===", "!==", "<", "<=", "≤", ">", ">=", "≥", "<:", ">:", "in", "isa"}
# The operators that are prefix ones too: `+(a)` is a prefix call, and only `+(a, b)` a call by name.
PREFIX = {"+", "-", "!", "~", "√", "∛", "∜", "¬", "&", "::", "<:", ">:"}
# Precedences of the forms that aren't binary calls. `=>` is between assignment and `?`, far below the
# other binary calls. A prefix operator binds tighter than `*` and looser than `^` (`-x ^ 2` is
# `-(x ^ 2)`).
P_ASSIGN, P_PAIR, P_COND, P_OR, P_AND, P_COMPARE, P_DECL, P_ATOM = 1, 2, 3, 5, 6, 7, 45, 50
PREC["=>"] = P_PAIR
RIGHT.add("=>")
P_UNARY = PREC["^"] - 1
# `a + b...` splats the sum, and `a < b...` compares with a splat: what `...` follows binds at least as
# a range does.
P_SPLAT = PREC[":"] - 1
# The operators of a `call-i`. `a <: b` isn't one: it reads as `(<: a b)`.
_INFIX = (set(PREC) | COMPARISON) - {"<:", ">:"}
# Those of a `call-pre`: `&a`, `::a` and `<:a` have heads of their own.
_CALL_PRE = PREFIX - {"&", "::", "<:", ">:"}
# Those of `op=`.
_UPDATE = {"+", "-", "*", "/", "//", "\\", "^", "÷", "%", "<<", ">>", ">>>", "&", "|", "⊻"}
# Those that can be a name, as in `f(+)` or `==(a, b)`: an operand elsewhere is bracketed, `(+) * a`.
_OPERATORS = (_INFIX | _CALL_PRE) - {":", "&", "in", "isa"}
# Words that no name can be. `public` alone on a line is the start of a declaration.
_KEYWORDS = set("baremodule begin break catch const continue do else elseif end export false finally for "
                "function global if import let local macro module public quote return struct true try using "
                "while".split())
# The only spellings that read back as the same leaf: Julia shows a literal's value, not its source.
# (A float's is `_julia_float`'s.)
_LITERALS = {"Integer": r"0|-?[1-9]\d*", "Bool": "true|false",
             "HexInt": "0x(?:[0-9a-f]{2}|[0-9a-f]{4}|[0-9a-f]{8}|[0-9a-f]{16}|[0-9a-f]{32})",
             "Float32": r"-?(?:0|[1-9]\d{0,2})\.(?:0|\d{0,2}[1-9])f0"}
_QUOTED = {"Char": r"'(?:[^'\\]|\\[abefnrtv\\'])'", "String": r'"(?:[^"\\$]|\\[abefnrtv\\"$])*"'}
# The forms that close with `end`.
_COMPOUND = ("if", "while", "for", "function", "let", "block")
# The fewest and most children of each head: the printer writes no more, so another would be lost.
_MANY = float("inf")
_ARITY = {
    "call": (1, _MANY), "call-i": (3, _MANY), "call-pre": (2, 2), "comparison": (5, _MANY), "curly": (1, _MANY),
    "ref": (1, _MANY), "=": (2, 2), "op=": (3, 3), "?": (3, 3), "||": (2, 2), "&&": (2, 2), "::-i": (2, 2),
    "<:": (2, 2), ">:": (2, 2), "<:-pre": (1, 1), ">:-pre": (1, 1), "...": (1, 1), "&": (1, 1),
    "juxtapose": (2, 2), "char": (1, 1), "string": (1, _MANY), "tuple": (2, _MANY), "tuple-p-,": (1, _MANY),
    "block-p": (1, _MANY), "toplevel-;": (2, _MANY), "if": (2, _MANY), "elseif": (2, 3), "while": (2, 2),
    "for": (2, 2), "outer": (1, 1), "let": (2, 2), "function": (2, 2), "function-=": (2, 2), "return": (0, 1),
    "break": (0, 0), "continue": (0, 0), "local": (1, _MANY), "global": (1, _MANY), "doc": (2, 2),
    "macrocall": (1, _MANY), "macrocall-p": (1, _MANY), "macro_name": (1, 1), "::-pre": (1, 1),
}


def _bin_prec(op):
    """A binary operator's precedence; a comparison's is the comparisons' level."""
    return P_COMPARE if op in COMPARISON else PREC[op]


class PrintError(ValueError):
    """A tree with no source, or with a form that the printer doesn't write."""


def _never(_top):
    return 0


def _op_text(leaf):
    return leaf.text


def _is(t, *heads):
    return isinstance(t, Node) and t.head in heads


def _shape(t):
    low, high = _ARITY.get(t.head, (0, _MANY))
    if not low <= len(t.children) <= high:
        raise PrintError(f"`{t.head}` with {len(t.children)} children: {t!r}")


def _op(t, allowed):
    """The operator `t`, one that its place takes."""
    if not (isinstance(t, Leaf) and t.kind == "Identifier" and t.text in allowed):
        raise PrintError(f"no operator for this place: {t!r}")
    return t.text


def _julia_float(x):
    """A `Float64` as Julia shows it."""
    # An infinity (`1.0e400`) is no literal: its `inf` is never the leaf's text.
    if x == 0 or 1e-4 <= abs(x) < 1e6 or math.isinf(x):
        return repr(x)
    sign, digits, exponent = decimal.Decimal(repr(x)).normalize().as_tuple()
    d = "".join(map(str, digits))
    return f"{'-' * sign}{d[0]}.{d[1:] or '0'}e{exponent + len(d) - 1}"


def _name(text):
    """Whether `text` is a name that Julia reads as itself: it rewrites some characters (`µ` to `μ`), and
    refuses some that Python takes."""
    return (text[:1].isidentifier() and all(ch in "!′″‴" or ("a" + ch).isidentifier() for ch in text)
            and text not in _KEYWORDS and unicodedata.normalize("NFC", text) == text
            and not set(text) & set("\u00b5\u025b\u00b7\u0387\u210f\u2212\u1885\u1886\u200c\u200d\u30fb\uff65"))


def _leaf(t):
    """A leaf's source: a name, an operator's name or a literal. A character and a string's text are
    written only by their nodes (`_quoted`)."""
    if t.kind == "Identifier":
        ok = t.text in _OPERATORS or _name(t.text)
    elif t.kind == "Float":
        ok = re.fullmatch(r"-?\d+\.\d+(e-?\d+)?", t.text) and t.text == _julia_float(float(t.text))
    else:
        ok = t.kind in _LITERALS and re.fullmatch(_LITERALS[t.kind], t.text, re.ASCII)
    if not ok:
        raise PrintError(f"no source reads back as the leaf {t!r}")
    return t.text


def _quoted(t, kind):
    """A character or a string's text, in its quotes, as Julia shows it."""
    if not (isinstance(t, Leaf) and t.kind == kind and t.text.isprintable() and re.fullmatch(_QUOTED[kind], t.text)):
        raise PrintError(f"expected a {kind} as Julia shows it, got {t!r}")
    return t.text


def _named(t):
    """A name, no operator and no literal: a macro's, or its module's."""
    if not (isinstance(t, Leaf) and t.kind == "Identifier" and _name(t.text)):
        raise PrintError(f"a macro's name is a name: {t!r}")
    return t.text


def _macro(t, draw):
    """A macro call's name, `@m` or `Base.@m`."""
    if _is(t, "macro_name"):
        _shape(t)
        return "@" + _named(t.children[0])
    if _is(t, ".") and len(t.children) == 2 and _is(t.children[1], "macro_name"):
        return _named(t.children[0]) + "." + _macro(t.children[1], draw)
    raise PrintError(f"a macro call starts with the macro's name: {t!r}")


def _defines(t):
    """Whether `t = x` defines a method, which Julia reads as `function-=`."""
    return _is(t, "call", "call-i", "call-pre") or _is(t, "::-i") and any(map(_defines, t.children[:1]))


def _prec(t):
    """The precedence of the form `t` prints as: the level an operand below it must reach unbracketed."""
    if isinstance(t, Leaf):
        if t.kind == "Identifier":
            return P_PAIR if t.text in _OPERATORS else P_ATOM
        # A negative number is a literal, but `-1 ^ 2` is `-(1 ^ 2)`: it binds like a unary minus.
        return P_UNARY if t.text.startswith("-") else P_ATOM
    _shape(t)
    h = t.head
    if h == "=":
        # A bare tuple on either side can't be bracketed with the assignment.
        return 0 if _is(t.children[0], "tuple") or not _prec(t.children[1]) else P_ASSIGN
    if h in ("op=", "function-=", "return", "break", "continue", "local", "global", "macrocall"):
        # A keyword takes all that follows it: `return a + b` returns the sum.
        return P_ASSIGN
    if h == "...":
        # No operator takes a splat as its operand but in brackets.
        return P_PAIR
    if h == "?":
        return P_COND
    if h == "||":
        return P_OR
    if h == "&&":
        return P_AND
    if h in ("comparison", "<:", ">:"):
        return P_COMPARE
    if h == "call-i":
        return _bin_prec(_op(t.children[1], _INFIX))
    if h in ("call-pre", "<:-pre", ">:-pre", "juxtapose", "&"):
        # `4y ^ 2` is `4 * (y ^ 2)`: juxtaposition binds like a prefix operator, looser than `^`.
        return P_UNARY
    if h in ("::-i", "::-pre"):
        return P_DECL
    if h == "tuple":
        return 0
    return P_ATOM


def source(tree, draw=_never):
    """Source that JuliaSyntax parses to `tree`. `draw(n)` (0 to n) chooses the layout where it doesn't
    show in the tree: spaces around operators, and parentheses that aren't needed."""
    if _is(tree, "toplevel"):
        # A string on the line before a statement documents it (`doc`): a blank line keeps them apart.
        out = ""
        for i, x in enumerate(tree.children):
            last = x.children[-1:] if _is(x, "toplevel-;") else (x,)
            documents = i + 1 < len(tree.children) and any(_is(y, "string") for y in last)
            out += _line(x, draw) + ("\n\n" if documents else "\n")
        return out or "\n"
    return _line(tree, draw)


def _line(t, draw):
    """One line of the top level: a statement, or several after `;`."""
    if _is(t, "toplevel-;"):
        _shape(t)
        return "; ".join(_documented(x, draw, 0) for x in t.children)
    return _documented(t, draw, 0)


def _documented(t, draw, indent):
    """A statement of the top level or of a `begin`, where alone a string documents what's on the next
    line (#2076)."""
    if not _is(t, "doc"):
        return _stmt(t, draw, indent)
    _shape(t)
    text, what = t.children
    if not _is(text, "string"):
        raise PrintError(f"a docstring is a string: {t!r}")
    return _src(text, draw) + "\n" + "    " * indent + _stmt(what, draw, indent)


def _wrap(t, need, draw, strict=False):
    """`t` as an operand where the context needs precedence `need` (more than `need` if `strict`)."""
    s = _src(t, draw)
    p = _prec(t)
    if p < need or (strict and p == need):
        if p == 0:
            raise PrintError("a bare tuple can't be bracketed without becoming `tuple-p`")
        return "(" + s + ")"
    # Now and then a bracket that isn't needed: it doesn't show in the tree.
    if p != 0 and draw(7) == 7:
        return "(" + s + ")"
    return s


def _need(t, need, draw):
    """As `_wrap`, but with no bracket that isn't needed, so that nothing more is drawn."""
    s = _src(t, draw)
    p = _prec(t)
    if p >= need:
        return s
    if p == 0:
        raise PrintError(f"a bare tuple can't stand here: {s}")
    return "(" + s + ")"


def _postfixed(s, t):
    """`s`, the source of `t`, before a `[` or a `{`: Julia takes neither after an `end`."""
    return "(" + s + ")" if _is(t, *_COMPOUND) and s[:1] != "(" else s


def _takes_commas(t):
    """Whether what follows `t` after a `,` would join it: a `return`, or an assignment of one."""
    return _is(t, "return", "local", "global", "macrocall") or _is(t, "=", "op=", "function-=") and _takes_commas(t.children[-1])


def _element(t, draw):
    """One of a list whose commas are its own: of a `[…]`, a `{…}` or a `let`."""
    s = _need(t, P_ASSIGN, draw)
    return "(" + s + ")" if _takes_commas(t) else s


def _infix(op, draw):
    # Spaces around an operator, or none. A word operator (`in`, `isa`) always has them, and so does
    # `:`, which needs them inside a `?`'s branches.
    return f" {op} " if op.isalpha() or op == ":" or draw(1) == 0 else op


def _join_infix(ops, parts, draw):
    """Operands with an infix operator between each two: spaced, or (drawn) not, unless an operand then
    starts or ends with an operator's character, which would lex as one longer operator (`a--b`, `a<|(b)`)."""
    out = parts[0]
    for op, x in zip(ops, parts[1:]):
        tight = _infix(op, draw) == op and not (x[:1] in "+-*/\\^%&|<>=!~:÷." or out[-1:] in "+-*/\\^%&|<>=!~:÷.")
        out += (op if tight else f" {op} ") + x
    return out


def _join(parts, sep=", "):
    return sep.join(parts)


def _block_lines(t, draw, indent, statement=None):
    """A block's statements, indented, each on a line of its own or (drawn) after a `;`: a block's tree
    doesn't show which, unlike the top level's."""
    if not isinstance(t, Node) or t.head != "block":
        raise PrintError(f"expected a block, got {t!r}")
    pad = "    " * indent
    out = ""
    for i, c in enumerate(t.children):
        if i == 0:
            out += pad
        elif draw(1):
            out += "; "
        else:
            # In a `begin` too, a string on the line before a statement documents it.
            out += ("\n\n" if _is(t.children[i - 1], "string") else "\n") + pad
        out += (statement or _stmt)(c, draw, indent)
    return out + "\n" if out else ""


def _condition(t, draw):
    """What an `if`, `elseif` or `while` tests: an assignment or a pair there is bracketed, or Julia
    refuses it."""
    return _wrap(t, P_PAIR + 1, draw)


def _iteration(t, draw):
    """One of a `for`'s specs, `x in xs`: written with `in`, `=` or `∈`, which the tree doesn't show."""
    if not isinstance(t, Node) or t.head != "in" or len(t.children) != 2:
        raise PrintError(f"a `for` iterates over `in`s, not {t!r}")
    var, over = t.children
    if _is(var, "outer"):
        _shape(var)
        name = "outer " + _need(var.children[0], PREC["|>"], draw)
        if re.match(r"outer (::|(in|isa|where)\b)", name):
            raise PrintError(f"`for {name}` reads as another iteration: {t!r}")
    else:
        name = _need(var, PREC["|>"], draw)
    return name + (" in ", " = ", " ∈ ")[draw(2)] + _wrap(over, PREC["|>"], draw)


def _stmt(t, draw, indent):
    """A statement (a block's child): an expression, a form that ends with `end`, or a macro call, whose
    last argument may end with `end` (#2077)."""
    if _is(t, *_COMPOUND):
        return _compound(t, draw, indent)
    if _is(t, "macrocall"):
        # A macro call with its arguments after spaces (#2077): a definition's long form ends with `end`.
        _shape(t)
        out = _macro(t.children[0], draw)
        for x in t.children[1:]:
            arg = _stmt(x, draw, indent)
            # Spaces part the arguments, and change how an expression reads: only a name, a literal, or
            # a definition or a bare tuple that is the one argument, stands without brackets.
            plain = isinstance(x, Leaf) and x.text not in _OPERATORS and x.text not in ("in", "isa", "where")
            alone = len(t.children) == 2 and (_is(x, "=", "function", "function-=") or _prec(x) == 0)
            if not (plain or alone):
                if _prec(x) == 0:
                    raise PrintError(f"a bare tuple is a macro's only argument, or none: {t!r}")
                arg = "(" + arg + ")"
            out += " " + arg
        return out
    return _src(t, draw, indent)


def _compound(t, draw, indent):
    pad = "    " * indent
    _shape(t)
    h, c = t.head, t.children
    if h == "block":
        return "begin\n" + _block_lines(t, draw, indent + 1, _documented) + pad + "end"
    if h == "while":
        return "while " + _condition(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1) + pad + "end"
    if h == "for":
        it = c[0]
        if not _is(it, "iteration") or not it.children:
            raise PrintError(f"a `for` needs its iterations: {t!r}")
        return ("for " + _join([_iteration(x, draw) for x in it.children]) + "\n" + _block_lines(c[1], draw, indent + 1)
                + pad + "end")
    if h == "if":
        out = "if " + _condition(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1)
        rest = c[2:]
        while rest:
            if len(rest) > 1:
                raise PrintError(f"one `elseif` or `else` follows a branch: {t!r}")
            r = rest[0]
            if _is(r, "elseif"):
                _shape(r)
                out += pad + "elseif " + _condition(r.children[0], draw) + "\n" + _block_lines(r.children[1], draw, indent + 1)
                rest = r.children[2:]
            else:
                out += pad + "else\n" + _block_lines(r, draw, indent + 1)
                rest = ()
        return out + pad + "end"
    if h == "function":
        # A name alone there is `(function f)`, with no block.
        sig = c[0]
        while _is(sig, "::-i") and sig.children:
            sig = sig.children[0]
        # `function -a` is an error, and `function -(a)` a call.
        if not (_is(sig, "call") or _is(c[0], "tuple-p", "tuple-p-,")):
            raise PrintError(f"a `function`'s signature is a call or a tuple: {t!r}")
        return "function " + _src(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1) + pad + "end"
    if h == "let":
        binds = c[0]
        if not _is(binds, "block"):
            raise PrintError(f"a `let`'s bindings are a block: {t!r}")
        return ("let " + _join([_element(b, draw) for b in binds.children]) + "\n" + _block_lines(c[1], draw, indent + 1)
                + pad + "end")
    raise PrintError(f"no compound form for {h}")


def _src(t, draw, indent=0):
    if isinstance(t, Leaf):
        return _leaf(t)
    _shape(t)
    h, c = t.head, t.children
    if h in _COMPOUND or h == "macrocall":
        return _stmt(t, draw, indent)
    if h == "macrocall-p":
        # `@m(a, b)`: the arguments in brackets, right after the name.
        return _macro(c[0], draw) + "(" + _join([_element(x, draw) for x in c[1:]]) + ")"
    if h == "call-i":
        a, op = c[0], _op(c[1], _INFIX)
        p = _bin_prec(op)
        right = op in RIGHT
        # A comparison's operand can't be another comparison: `a == b == c` would chain.
        chains = op in COMPARISON
        if op in NARY:
            if op == ":" and len(c) > 4:
                raise PrintError(f"`a:b:c:d` reads as `(a:b:c):d`: {t!r}")
            # The first operand can't be the same chain, or it would join it.
            same = _is(a, "call-i") and len(a.children) > 1 and a.children[1] == c[1]
            first = "(" + _src(a, draw) + ")" if same else _wrap(a, p, draw, strict=False)
            rest = [_wrap(x, p, draw, strict=True) for x in c[2:]]
            return _join_infix([op] * len(rest), [first] + rest, draw)
        if len(c) != 3:
            raise PrintError(f"a binary call with {len(c) - 1} operands: {t!r}")
        b = c[2]
        # A `?` before `=>` would take the pair into its last branch.
        left = _wrap(a, P_COND + 1 if op == "=>" else p, draw, strict=right or chains)
        right_s = _wrap(b, p, draw, strict=not right or chains)
        return _join_infix([op], [left, right_s], draw)
    if h in ("<:", ">:"):
        return _join_infix([h], [_wrap(x, P_COMPARE, draw, strict=True) for x in c], draw)
    if h in ("call-pre", "<:-pre", ">:-pre"):
        op, x = (_op(c[0], _CALL_PRE), c[1]) if h == "call-pre" else (h[:2], c[0])
        inner = _wrap(x, P_UNARY, draw)
        # `-1` would be a literal, and `--x` one operator: bracket a number, or another prefix call.
        if _is(x, "tuple-p", "tuple-p-,", "..."):
            # `-(a, b)`, `-()` and `-(a...)` are calls, and `- (a, b)` an error.
            raise PrintError(f"a prefix operator before this has no source: {_src(x, _never)}")
        # An operand that starts with an operator could join it (`--x`, and `-%(x)` since 1.14).
        if isinstance(x, Leaf) and x.kind in ("Integer", "Float") or not (
                inner[:1].isalpha() or inner[:1] in "_(\"'[:"):
            inner = "(" + _src(x, draw) + ")"
        elif inner[:1] == "(" and not _one_bracket(inner):
            # `!(2,) ^ y` would call `!` on `(2,)`: the whole operand in brackets of its own.
            inner = "(" + inner + ")"
        return op + inner
    if h == "comparison":
        if len(c) % 2 == 0:
            raise PrintError(f"a comparison ends in an operand: {t!r}")
        parts = [_wrap(x, P_COMPARE, draw, strict=True) for x in c[::2]]
        return _join_infix([_op(op, COMPARISON) for op in c[1::2]], parts, draw)
    if h in ("||", "&&"):
        p = P_OR if h == "||" else P_AND
        return _wrap(c[0], p, draw, strict=True) + f" {h} " + _wrap(c[1], p, draw)
    if h == "?":
        return (_cond_part(c[0], draw, True) + " ? " + _cond_part(c[1], draw, True) + " : "
                + _cond_part(c[2], draw, False))
    if h == "=":
        if _defines(c[0]):
            raise PrintError(f"`f() = x` reads as `function-=`: {t!r}")
        # A bare tuple on either side stays bare: in brackets it would be a `tuple-p`.
        if _is(c[0], "tuple"):
            _shape(c[0])
            left = _join([_wrap(x, P_COND + 1, draw) for x in c[0].children])
        else:
            left = _need(c[0], P_COND + 1, draw)
        return left + " = " + (_src(c[1], draw) if _prec(c[1]) == 0 else _wrap(c[1], P_ASSIGN, draw))
    if h == "op=":
        return _need(c[0], P_COND + 1, draw) + f" {_op(c[1], _UPDATE)}= " + _wrap(c[2], P_ASSIGN, draw)
    if h == "call":
        f = c[0]
        if isinstance(f, Leaf) and f.kind != "Identifier":
            raise PrintError(f"`1(x)` is a juxtaposition: {t!r}")
        fs = _src(f, draw) if isinstance(f, Leaf) else "(" + _src(f, draw) + ")"
        if _prec(f) == 0:
            raise PrintError(f"a bare tuple can't be called: {t!r}")
        args, params = list(c[1:]), None
        if args and _is(args[-1], "parameters"):
            params = args.pop()
        if isinstance(f, Leaf) and (f.text in PREFIX and len(args) == 1 and not _is(args[0], "...")):
            raise PrintError(f"`{f.text}` before one argument is a prefix call: {t!r}")
        s = fs + "(" + _join([_arg(a, draw) for a in args])
        if params is not None:
            s += "; " + _join([_arg(a, draw) for a in params.children])
        return s + ")"
    if h in ("tuple-p", "tuple-p-,"):
        if h == "tuple-p" and len(c) == 1:
            raise PrintError(f"`(a)` is only `a`, and `(a,)` a `tuple-p-,`: {t!r}")
        inner = _join([_arg(x, draw) for x in c])
        return "(" + inner + ("," if h == "tuple-p-," else "") + ")"
    if h == "tuple":
        return _join([_wrap(x, P_ASSIGN + 1, draw) for x in c])
    if h == "juxtapose":
        a, b = c
        left, right = _src(a, draw), _wrap(b, P_ATOM, draw)
        if isinstance(a, Node):
            # After a bracket, Julia juxtaposes by what is in it: not after `(a::T)`, `(&a)` or `(break)`.
            if not _is(a, "call", "call-i", "call-pre", "ref", "curly", "juxtapose"):
                raise PrintError(f"this can't be juxtaposed: {t!r}")
            left = "(" + left + ")"
        elif a.kind not in ("Integer", "Float", "Float32"):
            # `a(b)` is a call, and `truex` one name.
            raise PrintError(f"only a number or what's in brackets is juxtaposed: {t!r}")
        # Only a name, or what starts with one or a bracket, can follow a number: `35` is one number,
        # and so are `0x…`, `3e-1` and `3f0`. `2in` is an error.
        named = right[:1].isalpha() and not (isinstance(b, Leaf) and b.kind != "Identifier" or _is(b, *_COMPOUND)
                                             or re.match(r"(in|isa|where|true|false)\b", right))
        joins = left == "0" and right[:1] in "xXobOB" or re.match(r"[eEfF]([-+\d]|$)", right)
        if isinstance(a, Node) and not (named and not joins):
            raise PrintError(f"`(a)(b)` is a call: {t!r}")
        return left + (right if right[:1] == "(" or named and not joins else "(" + right + ")")
    if h == "::-i":
        return _wrap(c[0], P_DECL, draw, strict=True) + "::" + _wrap(c[1], P_DECL, draw, strict=True)
    if h == "::-pre":
        # An unnamed parameter, `::T` (#2078).
        return "::" + _wrap(c[0], P_DECL, draw, strict=True)
    if h == "curly":
        base = _postfixed(_need(c[0], P_ATOM, draw), c[0])
        return base + "{" + _join([_element(x, draw) for x in c[1:]]) + "}"
    if h == "ref":
        base = _postfixed(_wrap(c[0], P_ATOM, draw), c[0])
        return base + "[" + _join([_index(x, draw) for x in c[1:]]) + "]"
    if h == "return":
        return h + ("" if not c else " " + _src(c[0], draw))
    if h in ("local", "global"):
        if len(c) > 1:
            # `local a = 1, b` gives `a` the tuple `1, b`.
            return h + " " + _join([_need(x, P_ASSIGN + 1, draw) for x in c])
        if _is(c[0], "tuple"):
            raise PrintError(f"`{h} a, b` names two, not a tuple: {t!r}")
        return h + " " + _src(c[0], draw)
    if h in ("break", "continue"):
        return h
    if h == "function-=":
        if not _defines(c[0]):
            raise PrintError(f"`function-=` defines a call, or it reads as `=`: {t!r}")
        return _src(c[0], draw) + " = " + _wrap(c[1], P_ASSIGN, draw)
    if h == "...":
        return _wrap(c[0], P_SPLAT + 1, draw) + "..."
    if h == "&":
        s = _need(c[0], P_ASSIGN, draw)
        return "&" + (s if isinstance(c[0], Leaf) and _prec(c[0]) == P_ATOM else "(" + s + ")")
    if h == "block-p":
        # `(a; b)`, and `(a;)` for one statement, since `(a)` is only `a`.
        parts = [_stmt(x, draw, indent) for x in c]
        if not all(map(_prec, c)) or _is(c[0], "..."):
            # `(a...; b)` is a tuple.
            raise PrintError(f"no source in brackets gives this block: {t!r}")
        return "(" + _join(parts, "; ") + (";" if len(c) == 1 or draw(7) == 7 else "") + ")"
    if h == "string":
        return '"' + _string(c, draw) + '"'
    if h == "char":
        return _quoted(c[0], "Char")
    if h == "vect":
        return "[" + _join([_element(x, draw) for x in c]) + "]"
    raise PrintError(f"no printing for `{h}`")


def _string(c, draw):
    """What a string's quotes hold: its text, and `$x` or `$(…)` for each interpolation."""
    text = [isinstance(x, Leaf) and x.kind == "String" for x in c]
    out = ""
    for i, x in enumerate(c):
        if text[i]:
            body = _quoted(x, "String")[1:-1]
            if len(c) > 1 and (not body or i and text[i - 1]):
                raise PrintError(f"a string's text is one whole between interpolations: {c!r}")
            out += body
            continue
        # The next text's first character, which `$x` would take into the name if it could.
        after = c[i + 1].text[1:2] if i + 1 < len(c) and text[i + 1] else ""
        joins = after and (not after.isascii() or after.isalnum() or after in "_!")
        if isinstance(x, Leaf) and x.kind == "Identifier" and _name(x.text) and not joins:
            out += "$" + x.text
        else:
            out += "$(" + _wrap(x, P_ASSIGN, draw) + ")"
    return out


def _outside(s):
    """Each character of the source `s` that isn't in a string or a character, with its place and the
    number of brackets that hold it."""
    held = []  # the brackets and quotes open
    i = 0
    while i < len(s):
        ch = s[i]
        if held and held[-1] in "\"'":
            if ch == "\\":
                i += 1
            elif ch == held[-1]:
                held.pop()
            elif held[-1] == '"' and s[i:i + 2] == "$(":
                held.append("(")
                i += 1
        else:
            if ch in ")]}":
                held.pop()
            yield i, ch, len(held)
            if ch in "([{\"'":
                held.append(ch)
        i += 1


def _one_bracket(s):
    """Whether `s`, which starts with `(`, is one bracketed whole, `(…)`: its first `(` closes at its end."""
    return next(i for i, ch, depth in _outside(s) if ch == ")" and depth == 0) == len(s) - 1


def _cond_part(t, draw, strict):
    """A `?`'s part: a range in it is bracketed, or its `:` would read as the `?`'s own."""
    s = _wrap(t, P_COND, draw, strict)
    return "(" + s + ")" if _open_colon(s) else s


def _open_colon(s):
    """Whether `s` has a ` : ` outside brackets, strings and characters."""
    return any(ch == ":" and depth == 0 and s[i - 1:i] == " " and s[i + 1:i + 2] == " " for i, ch, depth in _outside(s))


def _index(t, draw):
    """An index. `begin` there is the first index, in brackets too, so no source gives a block in one."""
    s = _element(t, draw)
    if re.search(r"\bbegin\b", s):
        raise PrintError(f"a block in an index has no source: {s}")
    return s


def _arg(t, draw):
    """An argument in a call or a tuple. `=` there gives a keyword's value, or a parameter's default
    (`a::Int = 1`), and does so in brackets of its own too: an assignment as an argument is a `block`."""
    if (_is(t, "=") and len(t.children) == 2 and not _defines(t.children[0])
            and (isinstance(t.children[0], Leaf) or t.children[0].head == "::-i")):
        s = _src(t.children[0], draw) + " = " + _wrap(t.children[1], P_ASSIGN + 1, draw)
        return "(" + s + ")" if draw(7) == 7 else s
    return _wrap(t, P_ASSIGN + 1, draw)


# ---- Templates (#749)
#
# A template is a tree in S-expression text, with holes: `(call-i ?a + ?b)`. It is read once, and
# filled as often as a generator draws. `?a` stands for one tree and `?a...` for any number of
# children; `?a:Int` has a sort, which says what may fill it. What a sort means is the generator's: a
# name of its grammar (`expr`, `test`), or a type that it tracks (`Int`, `Bool`).

NUMBER = (("Integer", re.compile(r"-?\d+")), ("Float", re.compile(r"-?\d+\.\d+(e-?\d+)?")))
KINDS = {"Identifier", "Integer", "BinInt", "OctInt", "HexInt", "Float", "Float32", "Bool", "String", "Char"}
TOKEN = re.compile(r"""\s*(\(|\)|"(?:[^"\\]|\\.)*"(?:::\w+)?|[^\s()"][^\s()]*)""")
HOLE = re.compile(r"\?([a-z_]\w*)(?::(\w+))?(\.\.\.)?")


class TemplateError(ValueError):
    """A template that can't be read, or a hole that isn't filled as it asks."""


@dataclasses.dataclass(frozen=True)
class Hole:
    name: str
    sort: str = None
    many: bool = False


def atom(text):
    """The leaf `text` stands for, its kind from its spelling: `3`, `-2.5` and `5.0e-5` as Julia shows
    them, `true`, a string in its quotes, and otherwise a name or an operator. Any other kind is
    written out (`'a'::Char`)."""
    m = KIND.match(text)
    if m:
        if not m.group(1) or m.group(2) not in KINDS:
            raise TemplateError(f"`{m.group(2)}` isn't a leaf's kind: a declaration is `(::-i {m.group(1)} {m.group(2)})`")
        return Leaf(m.group(1), m.group(2))
    for kind, form in NUMBER:
        if form.fullmatch(text):
            return Leaf(text, kind)
    if text[:1].isdigit():
        raise TemplateError(f"what kind of number is `{text}`? Write it as `{text}::Kind`")
    return Leaf(text, "Bool" if text in ("true", "false") else "String" if text.startswith('"') else "Identifier")


def _read_template(text):
    """The tree `text` writes, a `Hole` where it has one."""
    tokens, at = [], 0
    text = text.rstrip()
    while at < len(text):
        m = TOKEN.match(text, at)
        if not m:
            raise TemplateError(f"can't read a template's `{text[at:]}`")
        tokens.append(m.group(1))
        at = m.end()

    def item(i):
        if i >= len(tokens) or tokens[i] == ")":
            raise TemplateError(f"a tree is missing in `{text}`")
        if tokens[i] != "(":
            hole = HOLE.fullmatch(tokens[i])
            if hole:
                return Hole(hole.group(1), hole.group(2), bool(hole.group(3))), i + 1
            if tokens[i].startswith("?") and len(tokens[i]) > 1:
                raise TemplateError(f"`{tokens[i]}` isn't a hole: `?name`, `?name:sort`, each with `...` or not")
            return atom(tokens[i]), i + 1
        if i + 1 >= len(tokens) or tokens[i + 1] in "()":
            raise TemplateError(f"a node without its head in `{text}`")
        head, children, i = tokens[i + 1], [], i + 2
        while i < len(tokens) and tokens[i] != ")":
            child, i = item(i)
            children.append(child)
        if i >= len(tokens):
            raise TemplateError(f"`({head}` isn't closed in `{text}`")
        return Node(head, tuple(children)), i + 1

    tree, end = item(0)
    if end != len(tokens):
        raise TemplateError(f"one tree to a template, and more follows it in `{text}`")
    if isinstance(tree, Hole) and tree.many:
        raise TemplateError(f"`{text}` has no node to hold its children")
    return tree


def _holes(tree):
    if isinstance(tree, Hole):
        return [tree]
    return [h for c in tree.children for h in _holes(c)] if isinstance(tree, Node) else []


class Template:
    """A tree with holes. `holes` lists them from left to right."""

    def __init__(self, text):
        self.text = text
        self.tree = _read_template(text)
        self.holes = tuple(_holes(self.tree))
        sorts = {}
        for h in self.holes:
            if sorts.setdefault(h.name, h) != h:
                raise TemplateError(f"`?{h.name}` is two different holes in `{text}`")
        self.names = frozenset(sorts)

    def fill(self, make=None, **given):
        """The tree with each hole filled, from left to right: from `given` by its name, and otherwise
        by `make(sort)`. A string given is an atom. A hole named twice is made once, and is the same
        tree in both places. Every hole must be filled, and everything given must have its hole."""
        extra = set(given) - self.names
        if extra:
            raise TemplateError(f"`{self.text}` has no hole `?{min(extra)}`")
        values = {}
        for h in self.holes:
            if h.name in values:
                continue
            if h.name in given:
                value = given[h.name]
            elif make is not None and h.sort is not None:
                value = make(h.sort)
            else:
                raise TemplateError(f"nothing fills `?{h.name}` in `{self.text}`")
            values[h.name] = self._checked(h, value)
        return _filled(self.tree, values)

    def _checked(self, hole, value):
        if hole.many and not isinstance(value, (list, tuple)):
            raise TemplateError(f"`?{hole.name}...` in `{self.text}` takes a list of trees, not {value!r}")
        trees = tuple(atom(v) if isinstance(v, str) else v for v in (value if hole.many else (value,)))
        for t in trees:
            if not isinstance(t, (Leaf, Node)):
                raise TemplateError(f"`?{hole.name}` in `{self.text}` takes a tree, not {t!r}")
        return trees


def _filled(tree, values):
    if isinstance(tree, Hole):
        return values[tree.name][0]
    if isinstance(tree, Leaf):
        return tree
    children = []
    for c in tree.children:
        children += values[c.name] if isinstance(c, Hole) else (_filled(c, values),)
    return Node(tree.head, tuple(children))


@functools.lru_cache(maxsize=None)
def template(text):
    """The template `text` writes, read the first time and kept."""
    return Template(text)
