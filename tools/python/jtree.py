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
import functools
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


# ---- Printing trees as source (#748)
#
# `source(tree, draw)` writes Julia source that JuliaSyntax parses back to `tree`. Parentheses around
# an expression don't appear in a tree, so the printer adds them where precedence needs them and,
# with `draw`, now and then where it doesn't. So do spaces around an infix operator. A few choices do
# show in the tree and belong to it, not to the layout: `;` between statements (`toplevel-;`), a
# tuple's parentheses (`tuple-p`), the short form of a function (`function-=`), and `-1` (a literal)
# against `-(1)` (`call-pre`).

# Julia's binary operators by precedence, lowest first (JuliaSyntax's PREC_* order), with right
# associativity marked. `+`, `*`, `++` and `:` chain into one call (`(call-i a + b c)`).
_LEVELS = [
    (("=>",), True),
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
PREFIX = {"+", "-", "!", "~", "√", "&", "::", "<:", ">:"}
# Precedences of the forms that aren't binary calls.
# A prefix operator binds tighter than `*` and looser than `^` (`-x ^ 2` is `-(x ^ 2)`).
P_ASSIGN, P_COND, P_OR, P_AND, P_COMPARE, P_DECL, P_ATOM = 1, 3, 5, 6, 7, 45, 50
P_UNARY = PREC["^"] - 1
# `a + b...` splats the sum, and `a < b...` compares with a splat: `...` binds just under a range.
P_SPLAT = PREC[":"] - 1


def _bin_prec(op):
    """A binary operator's precedence; a comparison's is the comparisons' level."""
    return P_COMPARE if op in COMPARISON else PREC[op]


class PrintError(ValueError):
    """A tree the printer doesn't know how to write."""


def _never(_top):
    return 0


def _op_text(leaf):
    return leaf.text


def _prec(t):
    """The precedence of the form `t` prints as: the level an operand below it must reach unbracketed."""
    if isinstance(t, Leaf):
        # A negative number is a literal, but `-1 ^ 2` is `-(1 ^ 2)`: it binds like a unary minus.
        return P_UNARY if t.text.startswith("-") and t.kind in ("Integer", "Float") else P_ATOM
    h = t.head
    if h in ("=", "op="):
        return P_ASSIGN
    if h == "?":
        return P_COND
    if h == "||":
        return P_OR
    if h == "&&":
        return P_AND
    if h == "comparison":
        return P_COMPARE
    if h == "call-i":
        return _bin_prec(t.children[1].text)
    if h == "...":
        return P_SPLAT
    if h in ("call-pre", "juxtapose", "&"):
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
    return _src(tree, draw)


def _wrap(t, need, draw, strict=False):
    """`t` as an operand where the context needs precedence `need` (more than `need` if `strict`)."""
    p = _prec(t)
    s = _src(t, draw)
    if p < need or (strict and p == need):
        if p == 0:
            raise PrintError("a bare tuple can't be bracketed without becoming `tuple-p`")
        return "(" + s + ")"
    # Now and then a bracket that isn't needed: it doesn't show in the tree.
    if p != 0 and draw(7) == 7:
        return "(" + s + ")"
    return s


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


def _block_lines(t, draw, indent):
    """A block's statements, indented, each on a line of its own or (drawn) after a `;`: a block's tree
    doesn't show which, unlike the top level's."""
    if not isinstance(t, Node) or t.head != "block":
        raise PrintError(f"expected a block, got {t!r}")
    pad = "    " * indent
    out = ""
    for i, c in enumerate(t.children):
        out += pad if i == 0 else "; " if draw(1) else "\n" + pad
        out += _stmt(c, draw, indent)
    return out + "\n" if out else ""


def _condition(t, draw):
    """What an `if`, `elseif` or `while` tests: an assignment there is bracketed, or Julia refuses it."""
    return _wrap(t, P_ASSIGN + 1, draw)


def _iteration(t, draw):
    """One of a `for`'s specs, `x in xs`: written with `in`, `=` or `∈`, which the tree doesn't show."""
    if not isinstance(t, Node) or t.head != "in" or len(t.children) != 2:
        raise PrintError(f"a `for` iterates over `in`s, not {t!r}")
    var, over = t.children
    outer = isinstance(var, Node) and var.head == "outer"
    name = "outer " + _src(var.children[0], draw) if outer else _src(var, draw)
    return name + (" in ", " = ", " ∈ ")[draw(2)] + _wrap(over, PREC["|>"], draw)


def _stmt(t, draw, indent):
    """A statement (a block's child): an expression, a form that ends with `end`, a docstring and what
    it documents, on the next line (#2076), or a macro call, whose last argument may end with `end`
    (#2077)."""
    if isinstance(t, Node) and t.head in ("if", "while", "for", "function", "let", "block"):
        return _compound(t, draw, indent)
    if isinstance(t, Node) and t.head == "macrocall":
        # A macro call with its arguments after spaces (#2077): a definition's long form ends with `end`.
        return "".join([_src(t.children[0], draw)] + [" " + _stmt(x, draw, indent) for x in t.children[1:]])
    if isinstance(t, Node) and t.head == "doc":
        if len(t.children) != 2:
            raise PrintError(f"a docstring is its string and what it documents: {t!r}")
        return _src(t.children[0], draw) + "\n" + "    " * indent + _stmt(t.children[1], draw, indent)
    return _src(t, draw, indent)


def _compound(t, draw, indent):
    pad = "    " * indent
    h, c = t.head, t.children
    if h == "block":
        return "begin\n" + _block_lines(t, draw, indent + 1) + pad + "end"
    if h == "while":
        return "while " + _condition(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1) + pad + "end"
    if h == "for":
        it = c[0]
        if it.head != "iteration" or not it.children:
            raise PrintError(f"a `for` needs its iterations: {t!r}")
        return ("for " + _join([_iteration(x, draw) for x in it.children]) + "\n" + _block_lines(c[1], draw, indent + 1)
                + pad + "end")
    if h == "if":
        out = "if " + _condition(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1)
        rest = c[2:]
        while rest:
            r = rest[0]
            if isinstance(r, Node) and r.head == "elseif":
                out += pad + "elseif " + _condition(r.children[0], draw) + "\n" + _block_lines(r.children[1], draw, indent + 1)
                rest = r.children[2:]
            else:
                out += pad + "else\n" + _block_lines(r, draw, indent + 1)
                rest = ()
        return out + pad + "end"
    if h == "function":
        return "function " + _src(c[0], draw) + "\n" + _block_lines(c[1], draw, indent + 1) + pad + "end"
    if h == "let":
        binds = c[0]
        return ("let " + _join([_src(b, draw) for b in binds.children]) + "\n" + _block_lines(c[1], draw, indent + 1)
                + pad + "end")
    raise PrintError(f"no compound form for {h}")


def _src(t, draw, indent=0):
    if isinstance(t, Leaf):
        return t.text
    h, c = t.head, t.children
    if h in ("toplevel", "toplevel-;"):
        sep = "; " if h == "toplevel-;" else "\n"
        return sep.join(_stmt(x, draw, 0) for x in c) + ("" if h == "toplevel-;" else "\n")
    if h in ("if", "while", "for", "function", "let", "block", "doc", "macrocall"):
        return _stmt(t, draw, indent)
    if h == "macro_name":
        return "@" + _src(c[0], draw)
    if h == "macrocall-p":
        # `@m(a, b)`: the arguments in brackets, right after the name.
        return _src(c[0], draw) + "(" + _join([_src(x, draw) for x in c[1:]]) + ")"
    if h == "." and len(c) == 2 and isinstance(c[0], Leaf) and isinstance(c[1], Node) and c[1].head == "macro_name":
        # A macro's qualified name, `Base.@m`.
        return c[0].text + "." + _src(c[1], draw)
    if h == "call-i":
        a, op = c[0], c[1]
        p = _bin_prec(op.text)
        right = op.text in RIGHT
        # A comparison's operand can't be another comparison: `a == b == c` would chain.
        chains = op.text in COMPARISON
        if op.text in NARY:
            # The first operand can't be the same chain, or it would join it.
            same = isinstance(a, Node) and a.head == "call-i" and a.children[1].text == op.text
            first = "(" + _src(a, draw) + ")" if same else _wrap(a, p, draw, strict=False)
            rest = [_wrap(x, p, draw, strict=True) for x in c[2:]]
            return _join_infix([op.text] * len(rest), [first] + rest, draw)
        if len(c) != 3:
            raise PrintError(f"a binary call with {len(c) - 1} operands: {t!r}")
        b = c[2]
        left = _wrap(a, p, draw, strict=right or chains)
        right_s = _wrap(b, p, draw, strict=not right or chains)
        return _join_infix([op.text], [left, right_s], draw)
    if h == "call-pre":
        op, x = c
        inner = _wrap(x, P_UNARY, draw)
        # `-1` would be a literal, and `--x` one operator: bracket a number, or another prefix call.
        if isinstance(x, Node) and x.head.startswith("tuple-p"):
            # `-(a, b)` and `-()` are calls, and `- (a, b)` an error: no source gives this tree.
            raise PrintError(f"a prefix call on a tuple has no source: {_src(x, _never)}")
        # An operand that starts with an operator could join it (`--x`, and `-%(x)` since 1.14).
        if isinstance(x, Leaf) and x.kind in ("Integer", "Float") or not (inner[:1].isalpha() or inner[:1] in "_(\"'[:"):
            inner = "(" + _src(x, draw) + ")"
        elif inner[:1] == "(" and not _one_bracket(inner):
            # `!(2,) ^ y` would call `!` on `(2,)`: the whole operand in brackets of its own.
            inner = "(" + inner + ")"
        return op.text + inner
    if h == "comparison":
        parts = [_wrap(x, P_COMPARE, draw, strict=True) for x in c[::2]]
        return _join_infix([op.text for op in c[1::2]], parts, draw)
    if h in ("||", "&&"):
        p = P_OR if h == "||" else P_AND
        return _wrap(c[0], p, draw, strict=True) + f" {h} " + _wrap(c[1], p, draw)
    if h == "?":
        return (_cond_part(c[0], draw, True) + " ? " + _cond_part(c[1], draw, True) + " : "
                + _cond_part(c[2], draw, False))
    if h == "=":
        # A bare tuple on the right stays bare: in brackets it would be a `tuple-p`.
        return _src(c[0], draw) + " = " + (_src(c[1], draw) if _prec(c[1]) == 0 else _wrap(c[1], P_ASSIGN, draw))
    if h == "op=":
        return _src(c[0], draw) + f" {c[1].text}= " + _wrap(c[2], P_ASSIGN, draw)
    if h == "call":
        f = c[0]
        fs = _src(f, draw) if isinstance(f, Leaf) and f.kind == "Identifier" and f.text[:1].isalpha() else "(" + _src(f, draw) + ")" if isinstance(f, Node) else _src(f, draw)
        args, params = list(c[1:]), None
        if args and isinstance(args[-1], Node) and args[-1].head == "parameters":
            params = args.pop()
        if isinstance(f, Leaf) and (f.text == "&" or f.text in PREFIX and len(args) == 1 and
                                    not (isinstance(args[0], Node) and args[0].head == "...")):
            raise PrintError(f"`{f.text}` before one argument is a prefix call: {t!r}")
        s = fs + "(" + _join([_arg(a, draw) for a in args])
        if params is not None:
            s += "; " + _join([_arg(a, draw) for a in params.children])
        return s + ")"
    if h in ("tuple-p", "tuple-p-,"):
        inner = _join([_arg(x, draw) for x in c])
        return "(" + inner + ("," if h == "tuple-p-," or len(c) == 1 else "") + ")"
    if h == "tuple":
        return _join([_wrap(x, P_ASSIGN + 1, draw) for x in c])
    if h == "juxtapose":
        a, b = c
        left, right = _src(a, draw), _wrap(b, P_ATOM, draw)
        # Only a name, or what starts with one or a bracket, can follow a number: `35` is one number,
        # and so are `0x…`, `3e-1` and `3f0`.
        named = right[:1].isalpha() and not (isinstance(b, Leaf) and b.kind != "Identifier" or
                                             isinstance(b, Node) and b.head == "block")
        joins = left == "0" and right[:1] in "xXobOB" or re.match(r"[eEfF]([-+\d]|$)", right)
        return left + (right if right[:1] == "(" or named and not joins else "(" + right + ")")
    if h == "::-i":
        return _wrap(c[0], P_DECL, draw, strict=True) + "::" + _wrap(c[1], P_DECL, draw, strict=True)
    if h == "::-pre":
        # An unnamed parameter, `::T` (#2078).
        return "::" + _wrap(c[0], P_DECL, draw, strict=True)
    if h == "curly":
        return _src(c[0], draw) + "{" + _join([_src(x, draw) for x in c[1:]]) + "}"
    if h == "ref":
        return _wrap(c[0], P_ATOM, draw) + "[" + _join([_index(x, draw) for x in c[1:]]) + "]"
    if h in ("return", "local", "global"):
        return h + ("" if not c else " " + _join([_src(x, draw) for x in c]))
    if h in ("break", "continue"):
        return h
    if h == "function-=":
        return _src(c[0], draw) + " = " + _wrap(c[1], P_ASSIGN, draw)
    if h == "...":
        return _wrap(c[0], P_SPLAT + 1, draw) + "..."
    if h == "&":
        return "&" + (_src(c[0], draw) if isinstance(c[0], Leaf) else "(" + _src(c[0], draw) + ")")
    if h == "block-p":
        # `(a; b)`, and `(a;)` for one statement, since `(a)` is only `a`.
        if not c:
            raise PrintError("`(;)` is a tuple: a `block-p` needs a statement")
        return "(" + _join([_stmt(x, draw, indent) for x in c], "; ") + (";" if len(c) == 1 or draw(7) == 7 else "") + ")"
    if h == "string":
        return '"' + "".join(x.text[1:-1] if x.kind == "String" else "$" + x.text for x in c) + '"'
    if h == "char":
        return c[0].text
    if h == "vect":
        return "[" + _join([_src(x, draw) for x in c]) + "]"
    raise PrintError(f"no printing for `{h}`")


def _one_bracket(s):
    """Whether `s` is one bracketed whole, `(…)`, its first `(` closing at its end."""
    depth, quote = 0, None
    for i, ch in enumerate(s):
        if quote:
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return i == len(s) - 1
    return False


def _cond_part(t, draw, strict):
    """A `?`'s part: a range in it is bracketed, or its `:` would read as the `?`'s own."""
    s = _wrap(t, P_COND, draw, strict)
    return "(" + s + ")" if _open_colon(s) else s


def _open_colon(s):
    """Whether `s` has a ` : ` outside brackets, strings and characters."""
    depth, quote = 0, None
    for i, ch in enumerate(s):
        if quote:
            if ch == "\\":
                continue
            if ch == quote:
                quote = None
        elif ch in "\"'":
            quote = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == ":" and depth == 0 and s[i - 1:i] == " " and s[i + 1:i + 2] == " ":
            return True
    return False


def _index(t, draw):
    """An index. `begin` there is the first index, in brackets too, so no source gives a block in one."""
    s = _src(t, draw)
    if re.search(r"\bbegin\b", s):
        raise PrintError(f"a block in an index has no source: {s}")
    return s


def _arg(t, draw):
    """An argument in a call or a tuple. `=` there gives a keyword's value, or a parameter's default
    (`a::Int = 1`), and does so in brackets of its own too: an assignment as an argument is a `block`."""
    if isinstance(t, Node) and t.head == "=" and (isinstance(t.children[0], Leaf) or t.children[0].head == "::-i"):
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
TOKEN = re.compile(r"""\s*(\(|\)|"(?:[^"\\]|\\.)*"|[^\s()"][^\s()]*)""")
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
