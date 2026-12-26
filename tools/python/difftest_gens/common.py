"""What more than one crate's operations use, for tools/python/difftest.py (#1768): choices, operands,
program generators. A name only one crate reaches belongs in that crate's module
(tools/python/difftest_split.py decides, and checks).
"""
from jtree import COMPARISON, PREFIX, Node, atom, source, template


W = 1 << 64


def more(c, average):
    """Whether a sequence goes on. A 0 ends it, so a sequence shrinks by deleting elements."""
    return c.draw(average) != 0


# Edge values of a word, the simplest first. The same as crates/rattle/check's.
EDGES = [0, 1, 2, W - 1, 1 << 63, (1 << 63) - 1, 1 << 32, (1 << 32) - 1, W - 2, 10]


def edgy_word(c):
    """Any word, an edge value about half the time."""
    pick = c.draw(19)
    if pick < len(EDGES):
        return EDGES[pick]
    return c.draw(W - 1)


# ---- Julia's operators, one table for every program generator (#605, #749)

ARITH = ["+", "-", "*"]
DIVIDE = ["÷", "%"]
COMPARE = ["==", "!=", "<", "<=", ">", ">="]
BITS = ["&", "|"]
SHIFTS = ["<<", ">>", ">>>"]
LOGIC = ["&&", "||"]
# What each generator's layer takes: M4's syntax, its evaluator (which has `/` with floats), M5's
# statements when they run (`===` for tuples).
OPERATORS = {
    "m4expr": ARITH + ["/", "%", "^"] + COMPARE + LOGIC + ["÷"],
    "m4prog": ARITH + DIVIDE + COMPARE + BITS + ["⊻"] + SHIFTS + ["===", "!=="] + LOGIC + ["≤", "≠"] + ["^"],
    "m5run": ARITH + DIVIDE + COMPARE + BITS + LOGIC + ["==="] + ["^"],
}
# The operators of compound assignment (`x += 1`).
ASSIGN_OPS = {
    "m5prog": ARITH + ["/", "%", "^"] + BITS + ["÷"],
    "m5run": ARITH + DIVIDE + BITS + ["^"],
}


def pick(c, choices):
    """One of `choices`, drawn; the first is the simplest."""
    return choices[c.draw(len(choices) - 1)]


# ---- Operands

def gen_nat(c):
    """A natural of a few limbs, or now and then of many, each limb an edge value about half the time."""
    average = 20 if c.draw(7) == 7 else 3
    n, k = 0, 0
    while k < 64 and more(c, average):
        n += edgy_word(c) << (64 * k)
        k += 1
    return n


def gen_f64_print(c):
    """A float's bits for printing: any pattern, or a value where Julia's layout changes (10^-6 to
    10^8, so plain and exponent forms both), short decimals among them, and whole numbers."""
    import struct
    k = c.draw(3)
    if k == 0:
        return gen_f64_bits(c)
    if k == 1:
        x = float(c.draw(10 ** 6)) * 10.0 ** (c.draw(14) - 9)
    elif k == 2:
        x = float(c.draw(1 << 53)) / float(1 << c.draw(60))
    else:
        x = float(c.draw(10 ** 7))
    if c.draw(1):
        x = -x
    return struct.unpack("<Q", struct.pack("<d", x))[0]


def gen_word(c):
    return edgy_word(c)


def gen_shift(c):
    """A shift or a bit index: small, or near the edge of a limb."""
    if c.draw(1) == 0:
        return c.draw(400)
    return max(0, 64 * c.draw(5) + c.draw(2) - 1)


def gen_exponent(c):
    """A small exponent, so that powers stay a few hundred limbs."""
    return c.draw(20)


# Julia's digits, and characters that aren't digits in any base. No space, sign or `_`, which Julia's
# `parse` reads and `Nat::from_text` doesn't.
TEXT_CHARS = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
NOT_DIGITS = b"!/:@[`{~"


def gen_text(c):
    """Text of up to 8 characters, mostly digits, as a number whose bytes are the text."""
    out = bytearray()
    for _ in range(c.draw(8)):
        if c.draw(9) == 0:
            out.append(NOT_DIGITS[c.draw(len(NOT_DIGITS) - 1)])
        else:
            out.append(TEXT_CHARS[c.draw(len(TEXT_CHARS) - 1)])
    return int.from_bytes(bytes(out), "big")


def gen_base(c):
    """A base for digits: a common one, or any from 2 to 62."""
    if c.draw(1) == 0:
        return [2, 10, 16, 8, 36, 62][c.draw(5)]
    return 2 + c.draw(60)


def gen_precision(c):
    """A precision in bits: a common one, or any from 1 to 300."""
    if c.draw(1) == 0:
        return [1, 2, 24, 53, 64, 113, 128, 63, 65][c.draw(8)]
    return 1 + c.draw(299)


def gen_f64(c):
    """A Float64's bit pattern, by its fields: a sign, an exponent field at its edges (subnormals and
    zero, the smallest normals, around 1, where integers stop being exact, the largest, and the
    infinities and NaNs) or anywhere, and digits that are edgy or anywhere."""
    sign = c.draw(1)
    if c.draw(1) == 0:
        field = [0, 1, 2, 1022, 1023, 1024, 1075, 1076, 2045, 2046, 2047][c.draw(10)]
    else:
        field = c.draw(2047)
    digits = edgy_word(c) % (1 << 52) if c.draw(1) == 0 else [0, 1, (1 << 52) - 1, 1 << 51][c.draw(3)]
    return (sign << 63) | (field << 52) | digits


def gen_float_literal(c):
    """A float literal as Julia writes one, biased to the edges of Float64's and Float32's ranges:
    decimal (exponent letter e or E, or f for a Float32) or hexadecimal (p), with `_` between some
    digits, a point, and an exponent near where values overflow or round to zero. Some mantissas are
    the edges themselves (the largest Float64, half the least subnormal, ...), at their full length."""

    def digits(alphabet, n):
        out = bytearray()
        for i in range(n):
            if i and c.draw(9) == 0:
                out += b"_"
            out.append(alphabet[c.draw(len(alphabet) - 1)])
        return bytes(out)

    def mantissa(alphabet, edges):
        if c.draw(2) == 0:
            return edges[c.draw(len(edges) - 1)]
        out = b"0." + b"0" * c.draw(30) if c.draw(4) == 0 else b""
        out += digits(alphabet, 1 + c.draw(19))
        if not out.startswith(b"0.") and c.draw(1):
            out += b"." + digits(alphabet, c.draw(12))
        return out

    def exponent(edges, top):
        sign = [b"", b"-", b"+"][c.draw(2)]
        n = edges[c.draw(len(edges) - 1)] + c.draw(4) - 2 if c.draw(3) else c.draw(top)
        return sign + str(max(n, 0)).encode()

    if c.draw(2) == 0:
        edges = [b"1", b"1.8", b"1.fffffffffffff8", b"1.fffffffffffff", b"1.fffffffffffff7", b"1.0000000000001",
                 b"1.fffffe", b"1.ffffff", b"1.fffffefffffff", b"0.8", b"2"]
        return int.from_bytes(b"0x" + mantissa(b"0123456789abcdef", edges) + b"p"
                              + exponent([0, 126, 128, 149, 150, 151, 1022, 1024, 1074, 1075, 1076, 1077], 3000), "big")
    edges = [b"1.7976931348623157", b"1.7976931348623158", b"1.797693134862315807937", b"1.7976931348623159",
             b"2.4703282292062327", b"2.4703282292062328", b"2.470328229206232720882", b"4.9406564584124654",
             b"3.4028235", b"3.40282357", b"1.4012984643", b"7.006492321624085", b"7.0064923216240862", b"1"]
    out = mantissa(b"0123456789", edges)
    if c.draw(4):
        out += [b"e", b"E", b"f"][c.draw(2)] + exponent([38, 39, 45, 46, 50, 307, 308, 309, 310, 323, 324, 325, 330, 400], 1000)
    return int.from_bytes(out, "big")


def gen_escape_text(c):
    """The inside of a string literal, biased to escapes: plain bytes, `\\r\\n` and `\\r`, one-letter
    escapes good and bad, `\\x`, `\\u` and `\\U` with too few, enough or too many hex digits (some out
    of Unicode's range), octal escapes up to and past 255, multi-byte UTF-8, and a `\\` at the end."""
    pieces = [b"a", b"Z", b" ", b"\r\n", b"\r", b"\n", "\u00e9".encode(), "\u2200".encode(), b"\\", b"\\n", b"\\t",
              b"\\e", b"\\q", b"\\$", b"\\\"", b"\\x", b"\\u", b"\\U", b"\\0", b"\\3", b"\\7", b"\\8", b"{"]
    hexes = b"0123456789abcdefABCDEFg"
    out = bytearray()
    for _ in range(c.draw(8)):
        out += pieces[c.draw(len(pieces) - 1)]
        for _ in range(c.draw(9) if c.draw(1) else 0):
            out.append(hexes[c.draw(len(hexes) - 1)])
    return int.from_bytes(bytes(out), "big")


def gen_char_text(c):
    """A character's bytes, as an error token starts with one, then maybe a byte more: control
    characters and the ones `repr` names (`\\e`, `'`, `\\`; not NUL, which a text can't start with here),
    printable ASCII, code points across
    Unicode (unassigned, private use, format characters, the last one), and bad UTF-8: overlong forms,
    surrogates, past U+10FFFF, a lone continuation, and a lead cut short."""
    points = [7, 8, 9, 10, 11, 12, 13, 27, 31, 32, 39, 65, 92, 126, 127, 0x80, 0x85, 0xa0, 0xad, 0xe9, 0x378, 0x200b,
              0x2028, 0x2200, 0xe000, 0xfeff, 0xfffd, 0xffff, 0x10000, 0x1f600, 0xe0001, 0x10ffff]
    bad = [b"\xc0\x80", b"\xc1\xbf", b"\xe0\x80\x80", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xf8\x88\x80\x80\x80",
           b"\x80", b"\xbf", b"\xc3", b"\xe2\x88", b"\xf0\x9f\x98", b"\xff"]
    k = c.draw(3)
    if k == 0:
        out = bad[c.draw(len(bad) - 1)]
    else:
        p = points[c.draw(len(points) - 1)] if k == 1 else c.draw(0x10ffff)
        if 0xd800 <= p <= 0xdfff or p == 0:
            p = 0xfffd
        out = chr(p).encode("utf-8", "surrogatepass")
    if c.draw(2) == 0:
        out += [b"a", b"\x80", b"\xc3", b"'"][c.draw(3)]
    return int.from_bytes(out, "big")


def gen_char_literal(c):
    """The text between a character literal's quotes (#70): a character's bytes (`gen_char_text`), or
    escapes that make one: `\\x` bytes that form a character, an overlong or cut-short one, or more
    than one; `\\u` and `\\U` across Unicode, surrogates and past U+10FFFF; octal; one-letter
    escapes good and bad; and sometimes a byte or an escape more, which makes it more than one."""
    def hexes(bs):
        return b"".join(b"\\x%02x" % b for b in bs)

    k = c.draw(5)
    if k == 0:
        n = gen_char_text(c)
        out = n.to_bytes((n.bit_length() + 7) // 8, "big")
    elif k == 1:
        # As `\x` escapes: whole characters, overlong, surrogate, past U+10FFFF, cut short, lone.
        forms = [b"\x41", b"\xc3\xa9", b"\xe2\x88\x80", b"\xf0\x9f\x98\x80", b"\xc0\x80", b"\xe0\x80",
                 b"\xe0\x80\x80", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", b"\xf8\x88", b"\xff", b"\x80",
                 b"\x80\x80", b"\xc3", b"\xf0\x9f\x98"]
        out = hexes(forms[c.draw(len(forms) - 1)])
    elif k == 2:
        out = hexes(bytes(c.draw(255) for _ in range(1 + c.draw(4))))
    elif k == 3:
        p = [0, 0x41, 0x7f, 0x80, 0xe9, 0x7ff, 0x800, 0xd7ff, 0xd800, 0xdfff, 0xe000, 0xffff, 0x10000, 0x10ffff,
             0x110000, 0xffffffff, c.draw(0x10ffff)][c.draw(16)]
        digits = b"%x" % p
        if p <= 0xffff and c.draw(1):
            out = b"\\u" + digits[:4]
        else:
            out = b"\\U" + digits[:8]
    else:
        out = [b"\\n", b"\\t", b"\\0", b"\\7", b"\\377", b"\\400", b"\\'", b"\\\\", b"\\q", b"\\", b"\\x",
               b"\\xg", b"\\u", b"\\U110000", b"a", "\u00e9".encode()][c.draw(15)]
    if c.draw(3) == 0:
        out += [b"a", b"\\n", b"\\x80", b"\x80", b"\\"][c.draw(4)]
    return int.from_bytes(out, "big")


def gen_source_text(c):
    """A few lines of Julia dense with what validate_tokens checks: strings and characters with
    escapes (good and bad, and characters of several), float literals at the range edges, and error
    tokens (invisible and unknown characters, invalid UTF-8, `**`, `1.+2`, a hex float without `p`, an
    unterminated comment, unbalanced bidirectional formatting), among names, calls and assignments."""

    def text(n):
        return n.to_bytes((n.bit_length() + 7) // 8, "big")

    def item():
        k = c.draw(9)
        if k == 0:
            return b'"' + text(gen_escape_text(c)) + b'"'
        if k == 1:
            body = [b"a", b"\\n", b"\\x41", b"\\u2200", b"\\q", b"ab", b"\\777", "\u00e9".encode(), b"\\U110000", b""][c.draw(9)]
            return b"'" + body + b"'"
        if k == 2:
            # A sign before a number is glued onto it, and its value reads past the sign.
            sign = [b"", b"", b"-", b"+", "\u2212".encode()][c.draw(4)]
            return sign + (text(gen_float_literal(c)) if c.draw(1) else str(c.draw(99)).encode())
        if k == 3:
            return ["\u200b".encode(), "\u00a0".encode(), b"\xff", b"\xed\xa0\x80", b"\xf5\x80\x80\x80", "\u2603".encode(), b"\x80"][c.draw(6)]
        if k == 4:
            # Last, bidirectional controls (#43): an unbalanced chunk, a balanced one, an unbalanced block comment.
            return [b"x**y", b"1.+2", b"0x1.8", b"2.x", b"#= open", b"x = 1", b"f(x, 2)", b"[1, 2]",
                    '"a\u202a"'.encode(), '"\u202c\u202a"'.encode(), "#= \u2067 =#".encode()][c.draw(10)]
        return [b"x", b"y", b"f(", b")", b"+", b"=", b"1", b"begin", b"end"][c.draw(8)]

    out = bytearray()
    for i in range(1 + c.draw(5)):
        if i:
            out += [b" ", b"\n", b"; ", b", "][c.draw(3)]
        out += item()
    return int.from_bytes(bytes(out), "big")


# ---- Programs as trees (#746): jtree's templates, printed with a layout drawn from the same stream
#
# `gen_m4_program`, `gen_m5_run_program` and `gen_def_run_program` build trees. The printer brackets
# them, so no generator has to know what binds tighter or which operators would lex as one.

def program(c, statements):
    """The program of these statements, printed: each on a line of its own, or after a `;`. A docstring
    (#2076) always starts a line, which is where Julia reads one."""
    lines = []
    for s in statements:
        if lines and not (isinstance(s, Node) and s.head == "doc") and c.draw(1):
            lines[-1].append(s)
        else:
            lines.append([s])
    tree = Node("toplevel", tuple(x[0] if len(x) == 1 else Node("toplevel-;", tuple(x)) for x in lines))
    return int.from_bytes(source(tree, c.draw).encode(), "big")


def comparison(c, parts):
    """Operands and the comparisons between them, `[a, "<", b]`. Julia reads `a < b == c` as one chain, so
    an operand that is a comparison mostly joins this one, and is now and then bracketed: chains grow
    as deep as the expression does. A comparison with a tuple stays apart, since in a chain the tuple
    would meet the next operator too."""
    row = []
    for x in parts:
        joins = isinstance(x, Node) and (x.head == "comparison" or x.head == "call-i" and x.children[1].text in COMPARISON)
        if joins and not any(isinstance(y, Node) and y.head.startswith("tuple") for y in x.children) and c.draw(3) != 3:
            row += x.children
        else:
            row.append(x)
    return template("(call-i ?x...)" if len(row) == 3 else "(comparison ?x...)").fill(x=row)


def exponent(c, name, operand):
    """A power's right side (#940): a number, a name, or a sum. Never a negative literal, bare or in
    brackets: Julia gives `x^-1` a method of its own, `Base.literal_pow`, which Verne runs only for some
    powers yet (#940, #793)."""
    k = c.draw(2)
    return atom(str(c.draw(70))) if k == 0 else name() if k == 1 else template("(call-i 0 + ?a)").fill(a=operand())


def infix(c, op, operand, name=None):
    """`operand() op operand()`; more operands of a `+` or `*` now and then, which are one node in Julia's
    tree (`a + b + c`); and chains of comparisons (`comparison`). `name()` makes a name for `^`'s right
    side (`exponent`), so a generator with `^` gives it."""
    if op in LOGIC:
        return template(f"({op} ?a:x ?b:x)").fill(lambda _: operand())
    if op in COMPARISON:
        return comparison(c, [operand(), op, operand()])
    if op == "^":
        return template("(call-i ?a ^ ?n)").fill(a=operand(), n=exponent(c, name, operand))
    operands = [operand(), operand()]
    while op in ("+", "*") and c.draw(5) == 5:
        operands.append(operand())
    return template("(call-i ?a ?op ?rest...)").fill(a=operands[0], op=op, rest=operands[1:])


def call(f, args):
    """`f(args...)`: a prefix call when that is what Julia reads, as in `+(a)`."""
    head = "call-pre" if f in PREFIX and len(args) == 1 else "call"
    return template(f"({head} ?f ?args...)").fill(f=f, args=args)


def assigns(tree):
    """Whether a tree is an assignment. As a call's argument it would be a keyword argument (#307)."""
    return isinstance(tree, Node) and tree.head == "="


def gen_m4_program(c):
    """Programs for M4's evaluator (#286): statements, as `;` or line breaks, of Int64, Bool and
    `nothing` expressions over the builtins `eval` has, globals `x` and `y` (and `z`, never set),
    comparison chains, `&&`, `||`, `begin` blocks, and `print` and `println`; half of them with
    floats, `/` and the conversions. No wide literals or other functions: those are Unsupported, by
    design (#293)."""
    ops = OPERATORS["m4prog"]
    # Not `&(..)`: Julia reads it as the old `ccall` address syntax, an error.
    calls = ["div", "rem", "mod", "fld", "cld", "xor", "println", "print", "+", "*", "|"]

    # Half the programs have floats, `/` and the conversions.
    with_floats = c.draw(1) == 1
    if with_floats:
        ops = ops + ["/"]
        calls = calls + ["Float64", "Int64", "Bool"]

    def literal():
        k = c.draw(11 if with_floats else 8)
        if k >= 9:
            return pick(c, ["1.5", "0.1", "5.0e-5", "1.0e300", "-0.0", "3.0"])
        if k < 7:
            return str(c.draw(20))
        return ["9223372036854775807", "-9223372036854775808", "4611686018427387904"][k - 7]

    def expr(depth):
        k = c.draw(10) if depth > 0 else c.draw(2)
        make = lambda _: expr(depth - 1)
        if k == 0:
            return atom(literal())
        if k == 1:
            return atom(pick(c, ["x", "y", "x", "y", "x", "y", "true", "z"]))
        if k == 2:
            return atom(pick(c, ["true", "false", "nothing"]))
        if k in (3, 4, 5):
            return infix(c, pick(c, ops), lambda: expr(depth - 1), name=lambda: atom("x"))
        if k == 6:
            return template("(call-pre ?op ?a:expr)").fill(make, op=pick(c, ["-", "!", "~", "+"]))
        if k == 7:
            return template(pick(c, ["?a:expr", "(block-p ?a:expr)", "(block-p ?a:expr ?b:expr)"])).fill(make)
        if k == 8:
            return call(pick(c, calls), arguments(depth - 1))
        if k == 9:
            return comparison(c, [expr(depth - 1), "<", expr(depth - 1), "<=", expr(depth - 1)])
        return template("(= ?x ?a:expr)").fill(make, x=pick(c, ["x", "y"]))

    def arguments(depth):
        """Up to three arguments, now and then a keyword one (#307), which no builtin takes. Each name
        once in a call, since a repeated one is an error in Julia's lowering: an assignment that would
        repeat one is in a block."""
        names, args = ["x", "y"], []
        for _ in range(c.draw(3)):
            a = expr(depth)
            if assigns(a):
                if a.children[0].text in names:
                    names.remove(a.children[0].text)
                else:
                    a = template("(block-p ?a)").fill(a=a)
            elif names and c.draw(9) == 0:
                a = template("(= ?x ?a)").fill(x=names.pop(), a=a)
            args.append(a)
        return args

    def statement():
        k = c.draw(5)
        if k < 2:
            return template("(= ?x ?a)").fill(x=pick(c, ["x", "y"]), a=expr(c.draw(3)))
        if k == 2:
            return call("println", arguments(c.draw(2)))
        if k == 3:
            return template("(block ?body...)").fill(body=[statement() for _ in range(1 + c.draw(1))])
        return expr(c.draw(3))

    # Most programs set `x` and `y` first, so that fewer stop at an UndefVarError.
    first = [] if c.draw(3) == 0 else [
        template("(= x ?a)").fill(a=literal()),
        template("(= y ?a)").fill(a=pick(c, ["true", "false", literal()]))]
    return program(c, first + [statement() for _ in range(1 + c.draw(4))])


def m4_expr(c, depth):
    """One of M4's expressions, nested `depth` deep."""
    expr = lambda d: m4_expr(c, d)
    k = c.draw(9) if depth > 0 else c.draw(3)
    if k == 0:
        # Decimal most often; hex, octal and binary (#308) now and then.
        n = c.draw(1000)
        # Within 64 bits: Julia makes a wider one a `@uint128_str` macro call, which ast doesn't (#293).
        return [str(n), str(n), str(n), hex(n), oct(n), bin(n), hex(n * 2**50)][c.draw(6)].encode()
    if k == 1:
        return [b"x", b"y", b"zz", b"f"][c.draw(3)]
    if k == 2:
        return [b"true", b"false", b"nothing"][c.draw(2)]
    if k == 3 or k == 4:
        op = pick(c, OPERATORS["m4expr"]).encode()
        sp = b" " if c.draw(1) else b""
        return expr(depth - 1) + sp + op + sp + expr(depth - 1)
    if k == 5:
        # In parentheses: `+` then `+(x;)` would lex as the `++` operator's call.
        return b"(" + [b"-", b"!", b"+"][c.draw(2)] + expr(depth - 1) + b")"
    if k == 6:
        # Parentheses, and now and then a block in them, `(a; b)`, whose parse holds a TOMBSTONE (#308).
        inner = [expr(depth - 1) for _ in range([1, 1, 1, 2, 3][c.draw(4)])]
        return b"(" + b"; ".join(inner) + (b";" if c.draw(7) == 0 else b"") + b")"
    if k == 7:
        # Arguments, now and then a keyword one, bare or in parentheses (`kw` in Julia's Expr, #307).
        def argument():
            if c.draw(4) == 0:
                kw = [b"x", b"y"][c.draw(1)] + b" = " + expr(depth - 1)
                return b"(" + kw + b")" if c.draw(1) else kw
            return expr(depth - 1)
        positional = b", ".join(argument() for _ in range(c.draw(3)))
        if c.draw(4) == 0:
            # Parameters after a `;` (#327): Julia's Expr has them second, `kw` inside.
            params = b", ".join([b"x = " + expr(depth - 1), expr(depth - 1), b"y = " + expr(depth - 1)][:1 + c.draw(2)])
            return b"f(" + positional + b"; " + params + b")"
        return b"f(" + positional + b")"
    return expr(depth - 1) + b" < " + expr(depth - 1) + b" <= " + expr(depth - 1)


def gen_m4_expr(c):
    """M4's expressions (#23, #284): integers (decimal, hex, octal, binary), names, `true`, `false`, `nothing`, arithmetic,
    comparisons and their chains, `!`, unary minus, `&&`, `||`, parentheses and blocks in them, calls and assignment, as
    statements separated by `;` or a line break. Floats wait for the evaluator's rounding (#289)."""
    out = bytearray()
    for i in range(1 + c.draw(2)):
        if i:
            out += [b"; ", b"\n"][c.draw(1)]
        if c.draw(3) == 0:
            out += [b"x", b"y"][c.draw(1)] + b" = "
        out += m4_expr(c, c.draw(4))
    return int.from_bytes(bytes(out), "big")


def gen_m5_program(c):
    """M5's statements (#332) around M4's expressions: `if`/`elseif`/`else`, `?:`, `while`, `for` (with `=`,
    `in` or `∈`, and several iterations), `let`, `begin`, compound assignment, `local`, `global`, `break` and
    `continue`, nested, separated by `;` or line breaks. Half are M4's programs, as before."""
    if c.draw(1):
        return gen_m4_expr(c)
    name = lambda: [b"x", b"y", b"i", b"zz"][c.draw(3)]
    expr = lambda: m4_expr(c, c.draw(2))

    def block(depth):
        sep = [b"; ", b"\n"][c.draw(1)]
        return sep.join(stmt(depth) for _ in range(c.draw(2))) if c.draw(5) else b""

    def stmt(depth):
        k = c.draw(12) if depth > 0 else 0
        if k <= 1:
            return expr()
        if k == 2:
            s = b"if " + expr() + b"\n" + block(depth - 1)
            for _ in range(c.draw(2) if c.draw(1) else 0):
                s += b"\nelseif " + expr() + b"\n" + block(depth - 1)
            if c.draw(1):
                s += b"\nelse\n" + block(depth - 1)
            return s + b"\nend"
        if k == 3:
            return b"(" + expr() + b" ? " + expr() + b" : " + expr() + b")"
        if k == 4:
            return b"while " + expr() + b"\n" + block(depth - 1) + b"\nend"
        if k == 5:
            def spec():
                return name() + [b" = ", b" in ", b" \xe2\x88\x88 "][c.draw(2)] + expr()
            specs = b", ".join(spec() for _ in range(1 + (c.draw(3) == 0)))
            return b"for " + specs + b"\n" + block(depth - 1) + b"\nend"
        if k == 6:
            binds = b", ".join([name(), name() + b" = " + expr()][c.draw(1)] for _ in range(c.draw(2)))
            return b"let " + binds + b"\n" + block(depth - 1) + b"\nend"
        if k == 7:
            return b"begin\n" + block(depth - 1) + b"\nend"
        if k == 8:
            op = pick(c, ASSIGN_OPS["m5prog"]).encode()
            return name() + b" " + op + b"= " + expr()
        if k == 9:
            word = [b"local ", b"global "][c.draw(1)]
            return word + b", ".join([name(), name() + b" = " + expr()][c.draw(1)] for _ in range(1 + c.draw(1)))
        if k == 10:
            return [b"break", b"continue"][c.draw(1)]
        return name() + b" = " + expr()

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt(1 + c.draw(2)) for _ in range(1 + c.draw(2))), "big")


def gen_def_program(c):
    """Function definitions (#656), for ast's conversion: `function f(args) body end`, the short form
    `f(args) = body` (whose body JuliaSyntax wraps in a block unless it is one), `function f end`, with
    arguments plain or annotated (`x::Int`), a return type, `return` with a value or alone (`(return
    nothing)`, #296 layer 6), and calls; the bodies M4's expressions or M5's statements. And type
    definitions (#740): `abstract type`, with and without a supertype, and `struct` and `mutable struct`,
    with fields plain or typed, on one line or several, some with docstrings (spliced, layer 6). A
    definition may have a docstring (`Core.@doc`'s call, layer 6)."""
    fname = lambda: [b"f", b"g", b"+", b"h2"][c.draw(3)]
    arg = lambda: [b"x", b"y", b"x::Int", b"y::Any", b"z::T"][c.draw(4)]
    expr = lambda: m4_expr(c, c.draw(2))

    def sig():
        name = fname()
        head = (b"(" + name + b")") if name == b"+" and c.draw(1) else name
        s = head + b"(" + b", ".join(arg() for _ in range(c.draw(3))) + b")"
        return s + b"::Int" if c.draw(3) == 0 else s

    def body():
        k = c.draw(4)
        if k == 4:
            return [b"return", b"x; return"][c.draw(1)]
        if k == 0:
            return b"return " + expr()
        if k == 1:
            return b"begin " + expr() + b"; " + expr() + b" end"
        if k == 2:
            return b"(" + expr() + b"; " + expr() + b")"
        return expr()

    def typedef():
        t = [b"S", b"P", b"Shape", b"Shape"][c.draw(3)]
        sup = [b"", b" <: Any", b" <: Integer", b" <: S"][c.draw(3)]
        if c.draw(1) == 0:
            return b"abstract type " + t + sup + b" end"
        word = [b"struct ", b"mutable struct "][c.draw(1)]
        fsep = [b"; ", b"\n"][c.draw(1)]
        # A docstring before a field needs a newline after it.
        doc = lambda: [b"", b'"doc"\n', b'"""\n  d\n  """\n', b'"d $x"\n'][c.draw(3)] if fsep == b"\n" else b""
        field = lambda: doc() + [b"a", b"b::Int", b"c::T", b"d::Any"][c.draw(3)]
        return word + t + sup + b"".join(fsep + field() for _ in range(c.draw(2))) + fsep + b"end"

    def stmt():
        k = c.draw(6)
        if k == 6:
            # A docstring before a definition: `Core.@doc`'s call on both.
            return [b'"doc"\n', b'"doc" ', b'"""\ndoc\n"""\n'][c.draw(2)] + [typedef, lambda: sig() + b" = " + body(),
                                                                             lambda: fname()][c.draw(2)]()
        if k == 4:
            return typedef()
        if k == 0:
            return b"function " + sig() + b"\n" + body() + b"\nend"
        if k == 1:
            return b"function " + sig() + b" " + body() + b" end"
        if k == 2:
            return sig() + b" = " + body()
        if k == 3:
            return b"function " + fname() + b" end"
        return fname() + b"(" + b", ".join(expr() for _ in range(c.draw(2))) + b")"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_args_program(c):
    """Arguments fixed by their head's row (#296 layer 2), for ast's conversion: calls, `ref`, `curly`,
    `tuple`, `vect` and `braces`, with `=` arguments (bare and in parentheses), and `parameters`
    after one `;` or several (JuliaSyntax nests them from the end)."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        k = c.draw(4)
        if k == 4:
            return b"g(" + name() + b")"
        return [name(), b"1", b"2.5", b"(x + 1)"][k]

    def arg():
        k = c.draw(4)
        if k == 3:
            return name() + b" = " + atom()
        if k == 4:
            return b"(" + name() + b"=" + atom() + b")"
        return atom()

    def params():
        return b"".join(b"; " + b", ".join(arg() for _ in range(c.draw(2))) for _ in range(c.draw(2)))

    def stmt():
        pos = b", ".join(arg() for _ in range(c.draw(3)))
        k = c.draw(5)
        if k == 0:
            return b"f(" + pos + params() + b")"
        if k == 1:
            # A `;` in brackets after a name makes a `typed_vcat`, so `ref` has no `parameters`.
            return name() + b"[" + pos + b"]"
        if k == 2:
            return b"T{" + pos + params() + b"}"
        if k == 3:
            return b"(" + pos + (b"," if pos and c.draw(1) else b"") + params() + b")"
        # `[;]` and `[; x]` are `ncat`s (layer 5), so `vect` and `braces` have an argument first.
        pos = pos or atom()
        if k == 4:
            return b"[" + pos + params() + b"]"
        return b"{" + pos + params() + b"}"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_call_program(c):
    """The rewrites of calls (#296 layer 3), for ast's conversion: a prefix `dotcall` (`f.(x; k=1)`) and
    an operator's (`x .+ y`, `.!x`), postfix `'` and `'ᵀ`, juxtaposition (`2x`), `.op=`, comparisons
    with dotted operators, a one-argument `.` first in a call or `curly` (in parentheses or not) and
    elsewhere, and `do` blocks after calls, with `parameters` and nested in another call; and
    `QuoteNode`s (layer 6): `a.b`'s name, also called (`f.a(x)`) or quoted already (`x.:y`), and quotes
    of names, literals, expressions and dotted operators, coalesced (`:(.=)`, `:.+`) or not (`:(.+)`)."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]
    dot_op = lambda: [b"+", b"*", b"-", b"==", b"<", b"|>", b"\\", b"^"][c.draw(7)]

    def atom():
        k = c.draw(5)
        if k == 4:
            return b"g(" + name() + b")"
        if k == 5:
            return b"(" + name() + b" + 1)"
        return [name(), b"1", b"2.5", name() + b"'"][k]

    def args():
        pos = [atom() for _ in range(c.draw(2))]
        if c.draw(2) == 0:
            pos.append(name() + b"=" + atom())
        text = b", ".join(pos)
        if c.draw(2) == 0:
            text += b"; " + name() + b"=" + atom()
        return text

    def do_block():
        params = [b"", b" " + name(), b" " + name() + b", " + name(), b" (" + name() + b", " + name() + b")"][c.draw(3)]
        return b" do" + params + b"\n " + atom() + b"\nend"

    def quoted():
        k = c.draw(3)
        if k == 0:
            return [b"a.b", b"a.b.c", b"x.:y", b"x.:(.+)", b"x.:(.=)", b"a.$b", b'a."b"', b"A.B.y1"][c.draw(7)]
        if k == 1:
            return name() + b"." + name() + b"(" + args() + b")"
        if k == 2:
            return b":" + [name(), b"1", b"2.5", b"true", b"(" + name() + b")", b"(" + name() + b".b)", b"(:" + name() + b")",
                           b'"s"', b"'c'", b"(" + atom() + b" + 1)"][c.draw(9)]
        # A dotted operator: a syntactic one's (`.=`, `.&&`) is coalesced, in parentheses too.
        op = [b"=", b"&&", b"||", b":=", b"+", b"-", b"~", b"==", b"::"][c.draw(8)]
        return [b":(." + op + b")", b":." + op, b"f(:(." + op + b"))", b":(." + op + b")(1)"][c.draw(3)]

    def expr():
        k = c.draw(13)
        if k == 12:
            return quoted()
        if k == 0:
            return b"f.(" + args() + b")"
        if k == 1:
            return atom() + b" ." + dot_op() + b" " + atom()
        if k == 2:
            return [b".!", b".-", b".+", b".\xe2\x88\x9a"][c.draw(3)] + atom()
        if k == 3:
            # `'ᵀ` is a postfix operator other than the adjoint.
            return atom() + [b"'", b"''", b"'\xe1\xb5\x80"][c.draw(2)]
        if k == 4:
            return [b"2", b"3"][c.draw(1)] + [name(), b"(" + name() + b" + 1)", name() + b"'", name() + b"^2"][c.draw(3)]
        if k == 5:
            return [name(), name() + b"[1]"][c.draw(1)] + b" ." + [b"+", b"*", b"-", b"^"][c.draw(3)] + b"= " + atom()
        if k == 6:
            ops = [b"<", b".<", b"==", b".==", b"<=", b".!="]
            return atom() + b"".join(b" " + ops[c.draw(5)] + b" " + atom() for _ in range(1 + c.draw(2)))
        if k == 7:
            return b"." + dot_op() + b"(" + atom() + b", " + atom() + b")"
        if k == 8:
            return b"(." + dot_op() + b")(" + atom() + b", " + atom() + b")"
        if k == 9:
            return [b"f(.+)", b"T{.+}", b"(.+)", b".*", b"x = .-", b"f.(.+)", b"T{(.+)}"][c.draw(6)]
        if k == 10:
            return b"f(" + args() + b")" + do_block()
        if k == 11:
            return b"h(f(" + args() + b")" + do_block() + b")"
        # A call of no arguments but its `do` block. (`f(x, y -> y)`, whose `->` is no `do` block,
        # waits on layer 4's `->`: ast's test has it.)
        return b"f()" + do_block()

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(expr() for _ in range(1 + c.draw(2))), "big")


def gen_name_program(c):
    """Names and definitions (#296 layer 4), for ast's conversion: macro calls (`@m`, `@.`, with and
    without parentheses, with a `do` block), `var"…"`, `module` and `baremodule`, `local` and `global`
    with `const` or a tuple, `import` and `using` paths, `where` with braces, `->` with each shape of
    arguments, the anonymous `function (xs...)`, and `try` with each set of clauses."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        return [name(), b"1", b"g(" + name() + b")", b"(" + name() + b" + 1)"][c.draw(3)]

    def macro():
        # Through a dotted name, Julia quotes the macro's name: `(. A (QuoteNode @m))` (layer 6).
        m = [b"@m", b"@.", b"@show", b"@A.m", b"A.@m", b"@A.B.m", b"A.@.", b"@A.:m"][c.draw(7)]
        k = c.draw(4)
        if k == 4:
            # String and command macros, through a dotted name too (``A.c`a` `` keeps Julia's `Core.@cmd`
            # call, a `GlobalRef`, layer 6), and bare commands.
            quote = [b'"', b"`", b'"""', b"```"][c.draw(3)]
            prefix = [name(), b"A." + name(), b""][c.draw(2)] if quote in (b"`", b"```") else name()
            return prefix + quote + [b"a", b"x y", b"a\\b", b"", b"ls $x"][c.draw(4)] + quote
        if k == 0:
            return m
        if k == 1:
            return m + b" " + b" ".join(atom() for _ in range(1 + c.draw(1)))
        args = b", ".join(atom() for _ in range(c.draw(2)))
        if c.draw(2) == 0:
            args += b"; " + name() + b"=" + atom()
        do = b" do " + name() + b"\n " + atom() + b"\nend" if k == 3 else b""
        return m + b"(" + args + b")" + do

    def path():
        dots = [b"", b".", b".."][c.draw(2)]
        return dots + b".".join(name().upper() for _ in range(1 + c.draw(2)))

    def arrow():
        left = [name(), b"(" + name() + b")", b"(" + name() + b",)", b"(" + name() + b", " + name() + b")",
                b"(" + name() + b"; " + name() + b"=1)", b"(" + name() + b";)", b"(;" + name() + b"=1)", b"()",
                b"(" + name() + b"...)", b"(" + name() + b"...; " + name() + b"=1)", name() + b"::Int",
                b"(" + name() + b"; " + name() + b")"][c.draw(11)]
        body = [atom(), b"begin " + atom() + b" end"][c.draw(1)]
        k = c.draw(2)
        if k == 0:
            return left + b" -> " + body
        if k == 1:
            return b"f(" + atom() + b", " + left + b" -> " + body + b")"
        return b"g = " + left + b" -> " + body

    def try_stmt():
        clauses = [b"\ncatch " + name() + b"\n " + atom(), b"\ncatch\n " + atom(), b""][c.draw(2)]
        if clauses and c.draw(1):
            clauses += b"\nelse\n " + atom()
        if not clauses or c.draw(1):
            clauses += b"\nfinally\n " + atom()
        return b"try\n " + atom() + clauses + b"\nend"

    def stmt():
        k = c.draw(10)
        if k == 8:
            return arrow()
        if k == 9:
            return try_stmt()
        if k == 10:
            sig = [b"(" + name() + b"...)", b"(" + name() + b"...,)", b"(" + name() + b")", b"(" + name() + b", " + name() + b")",
                   b"(" + name() + b"::Int...)"][c.draw(4)]
            return b"function " + sig + b"\n " + atom() + b"\nend"
        if k == 7:
            return name() + b" where " + [b"T", b"{T}", b"{T, S}"][c.draw(2)]
        if k == 0:
            return macro()
        if k == 1:
            return [b'var"' + name() + b'"', b'var"x y" + 1', b'f(var"a")'][c.draw(2)]
        if k == 2:
            body = b"; ".join(atom() for _ in range(c.draw(2)))
            return [b"module", b"baremodule"][c.draw(1)] + b" M\n" + body + b"\nend"
        if k == 3:
            scope = [b"local", b"global"][c.draw(1)]
            j = c.draw(3)
            if j == 0:
                return scope + b" const " + name() + b" = " + atom()
            if j == 1:
                return scope + b" (" + b", ".join(name() for _ in range(c.draw(2))) + b")"
            if j == 2:
                return scope + b" " + b", ".join(name() for _ in range(1 + c.draw(1)))
            return scope + b" " + name() + b" = " + atom()
        if k == 4:
            j = c.draw(3)
            if j == 0:
                return b"import " + path()
            if j == 1:
                return b"using " + path() + b": " + b", ".join(name() for _ in range(1 + c.draw(1)))
            if j == 2:
                return b"import " + path() + b" as " + name()
            return b"import " + path() + b", " + path()
        params = [b"T", b"{T}", b"{T, S}", b"{T <: Int}", b"{T, S; U}", b"{}"][c.draw(5)]
        if k == 5:
            return b"f(" + name() + b") where " + params + b" = " + atom()
        if k == 6:
            return b"function f(" + name() + b"::T) where " + params + b"\n " + atom() + b"\nend"
        return name() + b" where " + params

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join(stmt() for _ in range(1 + c.draw(2))), "big")


def gen_gen_program(c):
    """Generators and n-d arrays (#296 layer 5), for ast's conversion: generators and comprehensions
    (bare, in brackets, typed, as a call's argument) with one to three `for`s of one or two specs each
    (`in`, `=` or `∈`, over a name or a tuple), an `if` after a `for`'s specs; and `ncat`, `nrow` and
    `typed_ncat`, from runs of `;` of each depth between rows, a trailing run, and the empty ones."""
    name = lambda: [b"a", b"b", b"x", b"y1"][c.draw(3)]

    def atom():
        return [name(), b"1", b"g(" + name() + b")", b"(" + name() + b" + 1)"][c.draw(3)]

    def spec():
        lhs = [name(), b"(" + name() + b", " + name() + b")"][c.draw(1)]
        return lhs + [b" in ", b" = ", b" \xe2\x88\x88 "][c.draw(2)] + [name().upper(), b"1:3"][c.draw(1)]

    def for_part():
        text = b" for " + b", ".join(spec() for _ in range(1 + c.draw(1)))
        if c.draw(2) == 0:
            text += b" if " + atom()
        return text

    def generator():
        inner = atom() + b"".join(for_part() for _ in range(1 + c.draw(2)))
        return [b"(" + inner + b")", b"[" + inner + b"]", b"T[" + inner + b"]", b"f(" + inner + b")",
                b"sum(" + inner + b")"][c.draw(4)]

    def array():
        k = c.draw(9)
        if k == 9:
            return [b"[;;]", b"[;;;]", b"[1;;]", b"T[;;]", b"[1 2;;;]", b"[;]"][c.draw(5)]
        # A row written with spaces is along the second dimension already, so `;;` can't follow it.
        wide = c.draw(1) == 0
        depths = [1, 3, 4] if wide else [1, 2, 3, 4]
        row = lambda: b" ".join(atom() for _ in range(1 + (c.draw(1) if wide else 0)))
        items = [row()]
        for _ in range(1 + c.draw(3)):
            items.append(b";" * depths[c.draw(len(depths) - 1)])
            items.append(row())
        sep = [b" ", b""][c.draw(1)]
        text = sep.join(items)
        if c.draw(3) == 0:
            text += b";" * (3 if wide else 2 + c.draw(1))
        return [b"", b"T", b"Int"][c.draw(2)] + b"[" + text + b"]"

    sep = [b"; ", b"\n"][c.draw(1)]
    return int.from_bytes(sep.join([generator, array][c.draw(1)]() for _ in range(1 + c.draw(2))), "big")


# The sorts of `gen_def_run_program`'s expressions, each with its simplest values: `Type` is a type as
# a value, `IntType` only `Int` (what `::Type{Int}` takes), `Pair` a `Tuple{Int, Bool}`, and `TypeInt` a type
# and an `Int` in a tuple, a `Tuple{DataType, Int64}`: a type inside a tuple has its kind (#1004). `Println`
# and `Isa` are those functions, which `::typeof(println)` tells apart (#2088).
DEF_VALUES = {
    "Int": ["0", "1", "2", "3", "7", "9", "-2"],
    "Bool": ["true", "false"],
    "Type": ["Int", "Bool"],
    "IntType": ["Int"],
    "Pair": ["(tuple-p 1 true)"],
    "Tuple": ["(tuple-p)", "(tuple-p 1 true)"],
    "TypeInt": ["(tuple-p Int 1)", "(tuple-p Bool 1)"],
    # Functions as values, each a sort of its own, for `::typeof(f)` (#2088).
    "Println": ["println"],
    "Isa": ["isa"],
}
# A value of the first sort is one of the second.
DEF_WIDER = {("IntType", "Type"), ("Pair", "Tuple")}
# A parameter's annotations, and the sorts of argument each takes.
DEF_ANNOTATIONS = [
    ("?p", list(DEF_VALUES)), ("(::-i ?p Int)", ["Int"]), ("(::-i ?p Bool)", ["Bool"]), ("(::-i ?p Any)", list(DEF_VALUES)),
    ("(::-i ?p DataType)", ["Type"]), ("(::-i ?p (curly Type Int))", ["IntType"]), ("(::-i ?p Type)", ["Type"]),
    ("(::-i ?p (curly Union Int Bool))", ["Int", "Bool"]), ("(::-i ?p (curly Tuple Int Bool))", ["Pair"]),
    ("(::-i ?p (curly Union Bool DataType))", ["Bool", "Type"]),
    ("(::-i ?p (curly Union Bool (curly Tuple Int Bool) (curly Tuple)))", ["Bool", "Pair", "Tuple"]),
    ("(::-i ?p (curly Tuple (curly Union Bool Int) (curly Union Bool (curly Tuple Int))))", ["Pair"]),
    # A type inside a tuple (#1004, #1422): `(Int, 1)` is a `Tuple{DataType, Int}`, so the first takes it and
    # the third does; `Tuple{Type{Int}, Int}` takes no value at all, and its calls are Julia's `MethodError`.
    ("(::-i ?p (curly Tuple DataType Int))", ["TypeInt"]), ("(::-i ?p (curly Tuple (curly Type Int) Int))", ["TypeInt"]),
    ("(::-i ?p (curly Tuple (curly Union Int Type) Int))", ["TypeInt"]),
    # A curly whose head is a global holding a type (#2088, #1855): `TT = Tuple` and `UU = Union`, which
    # the program defines first when an annotation names them (`DEF_ALIASES`).
    ("(::-i ?p (curly TT Int Bool))", ["Pair"]), ("(::-i ?p (curly UU Bool (curly TT Int Bool)))", ["Bool", "Pair"]),
    ("(::-i ?p (curly Tuple (curly UU Bool Int) Bool))", ["Pair"]),
    # A call in a type (#2088): a function's own type, alone and in a union.
    ("(::-i ?p (call typeof println))", ["Println"]),
    ("(::-i ?p (curly Union Bool (call typeof isa) (call typeof println)))", ["Bool", "Isa", "Println"])]
# The globals that hold a type, for the annotations above that name them.
DEF_ALIASES = {"TT": "Tuple", "UU": "Union"}
# The operators that a local may hold (#745), as functions: what each takes and gives.
DEF_HELD = [("+", ["Int", "Int"], "Int"), ("-", ["Int", "Int"], "Int"), ("*", ["Int", "Int"], "Int"),
            ("==", ["Int", "Int"], "Bool"), ("<", ["Int", "Int"], "Bool")]
# How an expression of a sort is made from others: each hole's sort is the type its place needs.
DEF_FORMS = {
    "Int": ["(call-i ?a:Int + ?b:Int)", "(call-i ?a:Int - ?b:Int)", "(call-i ?a:Int * ?b:Int)", "(call-i ?a:Bool + ?b:Int)",
            "(call-i ?a:Int - ?b:Bool)", "(call-i ?a:Int * ?b:Bool)", "(call-i ?a:Int + ?b:Int ?c:Int)", "(call-i ?a:Int * ?b:Int ?c:Int)",
            "(call-i ?a:Int & ?b:Int)", "(call-i ?a:Int | ?b:Int)"],
    "Bool": ["(call-i ?a:Int < ?b:Int)", "(call-i ?a:Int < ?b:Int)", "(call-i ?a:Bool < ?b:Int)", "(call-i ?a:Int == ?b:Int)",
             "(comparison ?a:Int < ?b:Int < ?c:Int)", "(comparison ?a:Int == ?b:Int < ?c:Int)",
             "(comparison ?a:Int < ?b:Int == ?c:Int < ?d:Int)",
             "(call-i ?a:Bool == ?b:Bool)", "(call-i ?a:Bool & ?b:Bool)", "(call-i ?a:Bool | ?b:Bool)",
             "(call-i ?a:Type == ?b:Type)", "(call-i ?a:Tuple == ?b:Tuple)"],
}


def mentions(tree, name):
    """How many times `name` is written in `tree`."""
    if isinstance(tree, Node):
        return sum(mentions(x, name) for x in tree.children)
    return 1 if tree.text == name else 0


def swap(tree, old, new):
    """`tree` with the subtree `old` (that very one) replaced by `new`."""
    if tree is old:
        return new
    if isinstance(tree, Node):
        return Node(tree.head, tuple(swap(x, old, new) for x in tree.children))
    return tree


# Annotation macros on a definition, and hints alone in a body (#2077): lowering drops them.
DEF_ANNOTATION_MACROS = ["(macrocall (macro_name inline) ?d)", "(macrocall (macro_name noinline) ?d)",
                         "(macrocall (. Base (macro_name propagate_inbounds)) ?d)",
                         # `@boundscheck blk`, whose block always runs (#2077, the maintainer's answer B).
                         "(macrocall (macro_name boundscheck) ?d)"]
BODY_HINTS = ["(macrocall (macro_name inline))", "(macrocall (macro_name noinline))",
              "(macrocall (. Base (macro_name _propagate_inbounds_meta)))"]

# Declared return types (#2085), by the sort a body gives: the type, and the sort of what the call then
# gives. Its own type, a wider one, or one it converts to: `Int` from a `Bool`, and `Bool` from an `Int`,
# which throws an `InexactError` but for 0 and 1.
DEF_RETURN_TYPES = {
    "Int": [("Int", "Int"), ("Integer", "Int"), ("Any", "Int"), ("Bool", "Bool")],
    "Bool": [("Bool", "Bool"), ("Int", "Int"), ("Any", "Bool")],
    "Type": [("DataType", "Type"), ("Type", "Type"), ("Any", "Type")],
    "Tuple": [("Tuple", "Tuple"), ("Any", "Tuple")],
}

# Docstrings' texts (#2076): any, since lowering drops them.
DOC_TEXTS = ['"Doc."', '"Adds `x`."', '"f(x)\\n\\nTwice."']


def gen_def_run_program(c):
    """Programs with function definitions to run (#656): one to three definitions, long and short forms,
    with no parameters to two, plain or typed (`Int`, `Bool`, `Any`), a name now and then defined
    again (a redefinition, or a second method), `return` from an `if`, and a body's own local; then
    calls of them, printed. A body calls only functions defined before it, by other names, and none
    whose bodies can call back to it, so no call recurses, even through a redefinition, and every
    program ends. Type values (`Int`, `Bool`) are arguments too, and `::DataType`, `::Type{Int}` and
    `::Type` annotations, so that calls dispatch on `Core.TypeEgal{T}` (#655). `Union{…}` and
    `Tuple{…}` annotations, with the tuples `(1, true)` and `()` (#739), and curlies inside them
    (#764), `Type{Int}` among them, with `(Int, 1)` and `(Bool, 1)`: a type inside a tuple has its kind,
    so `Tuple{Type{Int}, Int}` takes neither (#1004). Curlies whose head is a global holding `Tuple` or `Union`
    (`TT{Int, Bool}`, #2088), which the program defines first, and `typeof(println)` (#2088), alone and in a
    union, with the functions `println` and `isa` as values. Now and then a default for the last parameter, or both, and calls that leave them out
    (#739): a parameter then sometimes has the function's own name, or the name of a function or a
    global that its default reads, and a default may assign an earlier parameter (#745). Or a Vararg
    last parameter (`b...`, `b::Int...`), called with one argument fewer or more (#739). A body or a
    `let` may call through a local that holds a function (#745), now and then one that an argument
    assigns, or that is undefined. Now and then a declared return type (`f(a)::Integer = …`, #2085), the
    body's sort's own type, a wider one, or one it converts to. Ends with `nothing`, so that no function is
    the outcome.

    Expressions are typed (#752): each is made for a sort, from forms whose holes have the sorts their
    places need, and a call passes what the callee's signature takes. Now and then one is of any sort
    instead, so some calls still have no method, or two that are ambiguous (both `MethodError`)."""
    T = template
    aliases = set()  # the globals of DEF_ALIASES that an annotation names
    signatures = {}  # (name, its annotations) -> the calls it takes: (name, argument sorts, result's sort)
    calls = {}  # name -> the names its methods' bodies call
    fits = lambda have, want: have == want or (have, want) in DEF_WIDER

    def reaches(n, target):
        """Whether calling `n` can reach `target`, through the bodies defined so far."""
        seen, todo = set(), [n]
        while todo:
            x = todo.pop()
            if x == target:
                return True
            if x not in seen:
                seen.add(x)
                todo.extend(calls.get(x, ()))
        return False

    def value(sort):
        return T(pick(c, DEF_VALUES[sort])).fill()

    def astray(sort):
        """The sort asked for, or now and then any."""
        return pick(c, list(DEF_VALUES)) if c.draw(15) == 15 else sort

    def able(me, scope=()):
        """The calls that a body of `me` may make: a redefinition must not close a cycle, so to no
        function whose bodies can call back to `me`; nor to one that a parameter's name in `scope`
        hides. Outside a definition `me` is None."""
        hidden = {me, *(p for p, _ in scope)}
        return [x for group in signatures.values() for x in group if x[0] not in hidden and not reaches(x[0], me)]

    def through_local(me, called, value, scope=()):
        """The two statements of a call through a local `t` (#745), and the sort it gives. The call is of
        the function's arity, or one more. Now and then its first argument assigns `t`, which doesn't
        change what is called, or `t` is undefined. `value(sort)` makes an argument."""
        def held():
            some = able(me, scope)
            f, takes, gives = pick(c, some if some and c.draw(3) else DEF_HELD)
            called.add(f)
            return f, takes, gives
        f, takes, gives = held()
        args = [value(s) for s in takes] + ([value("Int")] if c.draw(7) == 0 else [])
        if args and c.draw(3) == 0:
            args[0] = T("(block-p (= t ?f) ?a)").fill(f=held()[0], a=args[0])
        local = T("(local t)").fill() if c.draw(7) == 0 else T("(local (= t ?f))").fill(f=f)
        return [local, call("t", args)], gives

    def definition():
        me = pick(c, ["f", "g", "h"])
        called = set()

        def expr(sort, depth, scope, exact=False):
            """An expression of a sort, over the parameters in `scope` (each a name and its sort). An `exact`
            one's value is of that sort whenever it has one (#2085): never astray, nor a call or a parameter,
            whose value may be astray, though an operator's operands may be."""
            sort = sort if exact else astray(sort)
            make = lambda s: expr(s, depth - 1, scope)
            k = c.draw(4) if depth > 0 else 0
            if k == 1 or k == 2:
                forms = DEF_FORMS.get(sort)
                if forms:
                    return T(pick(c, forms)).fill(make)
            if k == 3 and not exact:
                some = [x for x in able(me, scope) if fits(x[2], sort)]
                if some:
                    f, takes, _ = pick(c, some)
                    called.add(f)
                    return call(f, [make(s) for s in takes])
            if k == 4:
                branch = lambda: expr(sort, depth - 1, scope, exact)
                return T("(? ?c:Bool ?a ?b)").fill(make, a=branch(), b=branch())
            near = [p for p, s in scope if fits(s, sort) and not exact]
            return atom(pick(c, near)) if near and c.draw(3) else value(sort)

        def default(name, sort, before):
            """A parameter's default (#739). It may read the parameters before it; now and then it
            assigns one, or reads the global of its own parameter's name (#745)."""
            k = c.draw(5)
            if k == 0 and name in global_names:
                return atom(name)
            made = expr(sort, 1, before)
            if k == 1 and before:
                p, s = pick(c, before)
                return T("(block-p (= ?p ?v) ?a)").fill(p=p, v=value(s), a=made)
            return made

        # Its parameters, each with an annotation, and the sort that the body reads it as.
        names = ["a", "b"][:c.draw(2)]
        annotated, takes = [], []
        for _ in names:
            text, sorts = pick(c, DEF_ANNOTATIONS)
            aliases.update(a for a in DEF_ALIASES if f" {a} " in text)
            annotated.append(text)
            takes.append(pick(c, sorts))
        # Now and then the last has a default, or both have, or it takes the rest of the arguments as a
        # tuple (#739).
        k_last = c.draw(4) if names else 3
        defaults = k_last in (0, 4)
        if defaults and len(names) == 2 and c.draw(2) == 0:
            # A parameter with the function's own name: the shorter method still calls the function (#745).
            names[0] = me
        both = defaults and len(names) == 2 and c.draw(2) == 0
        named = None
        if defaults and c.draw(2) == 0:
            # A parameter with the name of a function that its default calls (#745).
            before = list(zip(names, takes))[:-1]
            some = able(me, before)
            some = [x for x in some if fits(x[2], takes[-1])] or some
            if some:
                f, wants, _ = pick(c, some)
                called.add(f)
                names[-1], named = f, call(f, [expr(s, 0, before) for s in wants])
        typed = [T(text).fill(p=p) for text, p in zip(annotated, names)]
        scope = list(zip(names, takes))
        accepts = [takes]
        if defaults:
            last = named or default(names[-1], takes[-1], scope[:-1])
            typed[-1] = T("(= ?p ?v)").fill(p=typed[-1], v=last)
            accepts.append(takes[:-1])
            if both:
                typed[0] = T("(= ?p ?v)").fill(p=typed[0], v=default(names[0], takes[0], []))
                accepts.append([])
        elif k_last == 1:
            text, each = pick(c, [("?p", "Int"), ("(::-i ?p Int)", "Int"), ("(::-i ?p Bool)", "Bool")])
            annotated[-1] = f"(... {text})"
            typed[-1] = T(annotated[-1]).fill(p=names[-1])
            accepts = [takes[:-1] + [each] * n for n in (1, 0, 2)]
            scope[-1] = (names[-1], "Tuple")
        # Now and then a parameter under `@nospecialize`, which only hints (#2077).
        typed = [T("(macrocall-p (macro_name nospecialize) ?p)").fill(p=x)
                 if not (isinstance(x, Node) and x.head in ("=", "...")) and c.draw(5) == 5 else x for x in typed]
        sig = T("(call ?f ?params...)").fill(f=me, params=typed)
        gives = pick(c, ["Int", "Bool", "Int", "Bool", "Type", "Tuple"])
        k = c.draw(3)
        # Now and then a declared return type (#2085), which converts each value the method returns: then the
        # values returned are of the sort asked for, never astray, so that none fails to convert, a
        # `MethodError` that eval doesn't write yet (#836).
        typed_return = k < 3 and gives in DEF_RETURN_TYPES and c.draw(5) == 5
        if k < 3:
            body = expr(gives, 2 + c.draw(1), scope, typed_return)
        else:
            # Mostly plain values, so that more calls have a method.
            body, gives = through_local(me, called, lambda s: value(astray(s)) if c.draw(3) else expr(s, 1, scope), scope)
        if k == 3:
            if c.draw(4) == 4:
                # A hint alone, first in the body (#2077).
                body = [T(pick(c, BODY_HINTS)).fill()] + list(body)
            tree = T("(function ?sig (block ?body...))").fill(sig=sig, body=body)
        elif k == 0:
            tree = T("(function-= ?sig ?body)").fill(sig=sig, body=body)
        elif k == 1:
            tree = T("(function ?sig (block (local (= t ?body)) t))").fill(sig=sig, body=body)
        else:
            tree = T("(function ?sig (block (if ?c (block (return ?early))) ?body))").fill(
                sig=sig, body=body, c=expr("Bool", 1, scope), early=expr(gives, 1, scope, typed_return))
        if typed_return:
            rt, gives = pick(c, DEF_RETURN_TYPES[gives])
            tree = swap(tree, sig, T("(::-i ?s ?t)").fill(s=sig, t=atom(rt)))
        # Now and then a typed parameter that nothing reads is unnamed, `::T` (#2078).
        for x in typed:
            inner = x.children[0] if isinstance(x, Node) and x.head == "..." else x
            if isinstance(inner, Node) and inner.head == "::-i" and mentions(tree, inner.children[0].text) == 1 \
                    and c.draw(4) == 4:
                unnamed = T("(::-pre ?t)").fill(t=inner.children[1])
                tree = swap(tree, inner, unnamed)
        calls.setdefault(me, set()).update(called)
        # A definition with the same annotations replaces the one before.
        signatures[me, tuple(annotated)] = [(me, a, gives) for a in accepts]
        return tree

    def dressed(tree):
        """A definition, now and then under an annotation macro (#2077), and now and then with a docstring
        (#2076): lowering drops both. One draw decides both, a quarter each, so that the empty stream's
        program stays short."""
        k = c.draw(15)
        documentable = True
        if k >> 2 == 3:
            macro = pick(c, DEF_ANNOTATION_MACROS)
            tree = T(macro).fill(d=tree)
            # `@boundscheck` expands to an `if` around the definition, which Julia's `Docs` can't document.
            documentable = "boundscheck" not in macro
        if k & 3 == 3 and documentable:
            tree = T("(doc (string ?s) ?d)").fill(s=atom(pick(c, DOC_TEXTS)), d=tree)
        return tree

    # Now and then a global with a parameter's name.
    global_names = [n for n in ("a", "b") if c.draw(3) == 3]
    statements = [T("(= ?x ?v)").fill(x=n, v=value(pick(c, list(DEF_VALUES)))) for n in global_names]
    statements += [dressed(definition()) for _ in range(1 + c.draw(2))]
    # The aliases the annotations name, defined before anything else (#2088).
    statements = [T("(= ?x ?v)").fill(x=a, v=atom(DEF_ALIASES[a])) for a in sorted(aliases)] + statements
    # Now and then a docstring of a function's name or of a signature alone, which defines nothing (#2076).
    if c.draw(7) == 7:
        f, takes, _ = pick(c, able(None))
        alone = atom(f) if c.draw(1) else T("(call ?f ?x...)").fill(f=atom(f), x=[atom(n) for n in "abc"[:len(takes)]])
        statements.append(T("(doc (string ?s) ?x)").fill(s=atom(pick(c, DOC_TEXTS)), x=alone))
    plain = lambda sort: value(astray(sort))
    for _ in range(1 + c.draw(2)):
        f, takes, _ = pick(c, able(None))
        if c.draw(1) == 0:
            shown = T("(let (block) (block ?body...))").fill(body=through_local(None, set(), plain)[0])
        else:
            shown = call(f, [plain(s) for s in takes])
        statements.append(T("(call println ?a)").fill(a=shown))
    return program(c, statements + [atom("nothing")])


def gen_m5_run_program(c):
    """M5 programs that end, to run (#335): M5's statements over Int64, Bool and `nothing`. `if`/`elseif`/`else`,
    `?:`, `while`, `let`, `begin`, `local`, `global`, compound assignment, `break` and `continue` (in loops
    only), `print` and `println`. Each `while` counts on a counter of its own (`k1`, `k2`, `k3` by depth, set
    to 0 just before it), so that it runs at most three times. Tuples (#378) are held only in `tt`, which
    no other expression names, with scalar elements, and meet only indexing, `length`, `==`, `===` and
    printing (nested there): Julia orders tuples with `<`, which M5 doesn't. Destructuring (#378): a
    pattern of distinct names (nested, or after `local` or `global`) from a tuple literal (fewer elements
    than names is Julia's syntax error), from `tt`, or from a scalar. `for` (#338) over a short
    range (of small literals, empty too), a tuple literal, `tt`, or a scalar (a number iterates once,
    `nothing` not at all), with one or two specs, `break` and `continue`, some `outer`, and some a
    pattern of names (#390). `print` and `println` take keyword arguments now and then (#379), inline
    or after a `;`. Implicit multiplication (`2x`, `3(…)`, #395). `^` (#940), but by no negative literal
    (`2^-1`, which Julia gives a method of its own; not supported yet). Now and then a call of a name or
    of `tt`, whose value isn't callable (#1801). Not yet: strings, and literals no `Int64` holds."""
    T = template
    names = ["x", "y", "i", "zz"]
    name = lambda: atom(pick(c, names))

    def make(depth):
        """What a template's holes ask for, `depth` deep: an expression, a condition, an argument (no
        bare assignment, which would be a keyword there), a name, or a tuple literal."""
        rules = {"expr": expr, "test": test, "arg": argument, "tuple": tuple_lit, "name": lambda _: name()}
        return lambda sort: rules[sort](depth)

    def expr(depth):
        k = c.draw(7) if depth > 0 else c.draw(2)
        below = make(depth - 1)
        if k == 0:
            return atom(pick(c, [str(c.draw(20)), "true", "false", "nothing", "-3"]))
        if k == 1 or k == 2:
            return name()
        if k == 3:
            return infix(c, pick(c, OPERATORS["m5run"]), lambda: expr(depth - 1), name=name)
        if k == 4:
            if c.draw(3) == 0:
                # Implicit multiplication (#395): a number before a name or a bracketed expression.
                return T(pick(c, ["(juxtapose ?n ?a:name)", "(juxtapose ?n ?a:expr)"])).fill(below, n=str(c.draw(9)))
            return T(pick(c, ["(call-pre - ?a:expr)", "(call-pre ! ?a:expr)"])).fill(below)
        if k == 5:
            return comparison(c, [expr(depth - 1), "<", expr(depth - 1), "<=", expr(depth - 1)])
        if k == 6:
            return T("(? ?c:test ?a:expr ?b:expr)").fill(below)
        if k == 7 and c.draw(3) == 0:
            return tuple_expr(depth - 1)
        return T("(= ?x:name ?a:expr)").fill(below)

    def test(depth):
        # A condition: a comparison most often, so that more programs take their branches than stop at
        # a TypeError. Now and then two of them, under an `&&` or an `||`.
        if c.draw(3) == 0:
            return expr(depth)
        if c.draw(23) == 23:
            return infix(c, pick(c, LOGIC), lambda: test(max(depth - 1, 0)))
        return infix(c, pick(c, COMPARE), lambda: expr(depth))

    def argument(depth):
        # An assignment in a call or a tuple is a keyword argument or a named tuple's field: in a
        # block, it is an assignment.
        a = expr(depth)
        return T(pick(c, ["(block ?a)", "(block-p ?a)"])).fill(a=a) if assigns(a) else a

    def call_args():
        # Positional arguments; now and then keyword ones too (#379), inline or after a `;` (a bare
        # name there is `name = name`), their names distinct but now and then (Julia's syntax error,
        # #397).
        args = [argument(c.draw(2)) for _ in range(c.draw(2))]
        if c.draw(3) != 0:
            return args
        left = list(names)
        repeat = c.draw(7) == 0
        take = lambda: pick(c, left) if repeat else left.pop(c.draw(len(left) - 1))
        keyword = lambda: T("(= ?x ?a)").fill(x=take(), a=expr(c.draw(2)))
        for _ in range(c.draw(2)):
            args.insert(c.draw(len(args)), keyword())
        params = [take() if c.draw(2) == 0 else keyword() for _ in range(c.draw(2))]
        return args + ([T("(parameters ?kw...)").fill(kw=params)] if params or c.draw(3) == 0 else [])

    def tuple_of(items):
        return T("(tuple-p-, ?x...)" if len(items) == 1 else "(tuple-p ?x...)").fill(x=items)

    def tuple_lit(depth):
        return tuple_of([argument(c.draw(max(depth, 0))) for _ in range(c.draw(3))])

    def destructure(depth):
        # Distinct names; a tuple literal on the right has at least as many elements as the pattern.
        left = list(names)
        taken = [left.pop(c.draw(len(left) - 1)) for _ in range(2 + c.draw(1))]
        args = lambda n, d: [argument(d) for _ in range(n)]
        if c.draw(2) == 0:
            pattern = T("(tuple ?a ?rest)").fill(a=taken[0], rest=tuple_of(taken[1:]))
            k = c.draw(2)
            rhs = tuple_of([argument(depth), tuple_of(args(len(taken) - 1, 0))]) if k == 0 else None
        else:
            pattern = T("(tuple ?x...)").fill(x=taken)
            k = c.draw(4)
            rhs = (tuple_of(args(len(taken) + c.draw(1), depth)) if k == 0 else tuple_of(taken[::-1]) if k == 3
                   else tuple_of(args(1, depth)) if k == 4 else None)
        if rhs is None:
            rhs = atom("tt") if k == 1 else expr(depth)
        return T(pick(c, ["(= ?p ?v)", "(= ?p ?v)", "(local (= ?p ?v))", "(global (= ?p ?v))"])).fill(p=pattern, v=rhs)

    def tuple_expr(depth):
        def make(sort):
            return {"small": lambda: atom(pick(c, ["0", "1", "2", "3", "-1"])),
                    "count": lambda: atom(pick(c, ["0", "2", "9", "-1", "true", "i"])),
                    "index": lambda: atom(pick(c, ["1", "2", "0", "true", "i"])),
                    "any": lambda: atom(pick(c, ["0", "1", "2", "3", "-1", "true", "false", "i"])),
                    "name": name, "tuple": lambda: tuple_lit(depth), "arg": lambda: argument(depth)}[sort]()
        if c.draw(3) == 0:
            # #405: `first`/`last` of a range and a count, and several indices (trailing `1`s).
            forms = [["(call length (call first (call-i ?a:small : ?b:small) ?n:count))",
                      "(call length (call last (call-i ?a:small : ?b:small) ?n:count))"],
                     ["(ref (call-i ?a:small : ?b:small) ?i:index ?j:index)"], ["(ref ?x:name ?i:index ?j:index)"]]
        else:
            forms = [["(ref tt ?i:any)"], ["(call length tt)", "(call length ?t:tuple)"],
                     ["(call-i tt == ?t:tuple)", "(call-i tt != ?t:tuple)", "(call-i tt === ?t:tuple)"],
                     ["(ref ?t:tuple ?i:index)"], ["(call length ?a:arg)"]]
        return T(pick(c, pick(c, forms))).fill(make)

    def printed(args):
        return call(pick(c, ["print", "println"]), args)

    def block(depth, loop):
        return [s for _ in range(c.draw(3)) for s in stmt(depth, loop)]

    def iterand():
        # Something short.
        k = c.draw(3)
        if k == 0:
            return T("(call-i ?a : ?b)").fill(a=str(c.draw(3)), b=str(c.draw(3)))
        return tuple_lit(1) if k == 1 else atom("tt") if k == 2 else expr(1)

    def iterations():
        if c.draw(3) == 0:
            # A pattern of distinct names takes each element apart (#390).
            a, b = pick(c, [("x", "y"), ("i", "zz"), ("y", "i")])
            over = pick(c, ["(tuple-p (tuple-p ?a:arg ?b:arg) (tuple-p ?c:arg ?d:arg))", "tt", "(tuple-p-, (tuple-p ?a:arg ?b:arg))"])
            specs = [T("(in (tuple-p ?x ?y) ?over)").fill(x=a, y=b, over=T(over).fill(make(1)))]
        else:
            outer = c.draw(3) == 0 and c.draw(1) == 1
            specs = [T("(in (outer ?x) ?over)" if outer else "(in ?x ?over)").fill(x=name(), over=iterand())]
        if c.draw(3) == 0:
            specs.append(T("(in ?x ?over)").fill(x=name(), over=iterand()))
        return specs

    def branches(depth, loop):
        """What follows an `if`'s condition: its block, and now and then `elseif`s and an `else`."""
        out = [T("(block ?body...)").fill(body=block(depth, loop))]
        k = c.draw(3)
        if k == 1:
            out.append(T("(block ?body...)").fill(body=block(depth, loop)))
        elif k > 1:
            out.append(T("(elseif ?c ?rest...)").fill(c=test(c.draw(2)), rest=branches(depth, loop)))
        return out

    def stmt(depth, loop):
        """One statement, as a list: a `while` comes with the statement that sets its counter."""
        value = lambda sort: {"name": lambda _: name(), "expr": expr, "test": test}[sort](c.draw(2))
        if c.draw(5) == 0:
            # Tuples: `tt` set, printed (nested too), or read; or a destructuring.
            if c.draw(2) == 0:
                return [destructure(1)]
            k = c.draw(2)
            if k == 0:
                return [T("(= tt ?a:tuple)").fill(make(1))]
            if k == 1:
                return [printed([T(pick(c, ["tt", "?a:tuple", "(tuple-p ?a:tuple tt)"])).fill(make(1))])]
            return [tuple_expr(1)]
        k = c.draw(11) if depth > 0 else c.draw(3)
        if k == 0:
            return [T("(= ?x:name ?a:expr)").fill(value)]
        if k == 1:
            op = pick(c, ASSIGN_OPS["m5run"])
            right = exponent(c, name, lambda: expr(0)) if op == "^" else expr(c.draw(1))
            return [T("(op= ?x:name ?op ?a)").fill(value, op=op, a=right)]
        if k == 2:
            return [printed(call_args())]
        if k == 3:
            # Now and then an `&` (#405): Julia's invalid syntax, ahead of the statement's other errors.
            return [expr(c.draw(3)) if c.draw(31) else T("(call print (& ?x:name))").fill(value)]
        if k == 4:
            return [T("(if ?c:test ?rest...)").fill(value, rest=branches(depth - 1, loop))]
        if k == 5 and c.draw(1) == 0:
            return [T("(for (iteration ?specs...) (block ?body...))").fill(specs=iterations(), body=block(depth - 1, True))]
        if k == 5 or k == 6:
            # The counter bounds the loop whatever the rest of the condition is: `&&` is the root, and
            # the printer brackets an `||` under it.
            count = "(call-i (= ?k (call-i ?k + 1)) <= 3)"
            t = T(pick(c, [f"(while {count} (block ?body...))", f"(while (&& {count} ?c:test) (block ?body...))"]))
            counter = f"k{4 - depth}"
            return [T("(= ?k 0)").fill(k=counter), t.fill(make(c.draw(1)), k=counter, body=block(depth - 1, True))]
        if k == 7:
            binds = [T(pick(c, ["?x:name", "(= ?x:name ?a:expr)"])).fill(make(c.draw(1))) for _ in range(c.draw(2))]
            return [T("(let (block ?binds...) (block ?body...))").fill(binds=binds, body=block(depth - 1, loop))]
        if k == 8:
            return [T("(block ?body...)").fill(body=block(depth - 1, loop))]
        if k == 9:
            return [T(pick(c, [f"({word} {what})" for word in ("local", "global")
                               for what in ("?x:name", "(= ?x:name ?a:expr)", "?x:name ?y:name")])).fill(make(c.draw(1)))]
        if loop:
            return [T(pick(c, ["(break)", "(continue)"])).fill()]
        return [T("(= ?x:name ?a:expr)").fill(value)]

    # Most programs set the names first, so that fewer stop at an UndefVarError.
    first = [] if c.draw(3) == 0 else [T(t).fill() for t in (
        "(= x 1)", "(= y 2)", "(= i 0)", "(= zz true)", "(= tt (tuple-p 1 2.5 nothing))")]
    stmts = first + [s for _ in range(1 + c.draw(3)) for s in stmt(3, False)]
    if c.draw(7) == 0:
        # A value called (#1801): a number, a `Bool`, `nothing` or a tuple isn't callable; now and then
        # with a keyword argument, through `Core.kwcall` (#1847).
        stmts.append(T(pick(c, ["(call ?f:name ?a:arg)", "(call tt ?a:arg)", "(call ?f:name)", "(call ?f:name (= k ?a:arg))",
                                "(call tt ?a:arg (parameters (= k ?b:arg)))"])).fill(make(1)))
    return program(c, stmts)


F64_EDGES = [0, 1 << 63, 0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000000, 0xfff8000000000000,
             0x7ff8000000000001, 0xfff8000000000002, 0x7ff0000000000001, 0xfff0000000000003, 0x7ff7ffffffffffff,
             0x0000000000000001, 0x8000000000000001, 0x000fffffffffffff, 0x0010000000000000, 0x7fefffffffffffff,
             0xffefffffffffffff, 0x3ff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x3fe0000000000000]


def gen_f64_bits(c):
    """A Float64's bits: zeros, infinities, quiet and signalling NaNs with payloads and either sign,
    subnormals, the extremes, ±1, or any bits."""
    if c.draw(1):
        return F64_EDGES[c.draw(len(F64_EDGES) - 1)]
    return c.draw(W - 1)


def gen_f64_any(c):
    """A Float64's bits: gen_f64's fields (the exponent's edges, subnormals, NaN payloads) or
    gen_f64_bits' edges and any bits."""
    return gen_f64(c) if c.draw(1) else gen_f64_bits(c)


def gen_int_near(c):
    """An Int64 word where floats stop being exact or Int64 ends: small, 2^53 and its neighbours, ±2^62,
    ±2^63 and their neighbours; otherwise any edgy word."""
    k = c.draw(2)
    if k == 0:
        v = c.draw(2000) - 1000
    elif k == 1:
        v = [2**53, 2**53 + 1, 2**53 - 1, -(2**53) - 1, 2**62, -(2**62), 2**63 - 1, -(2**63), -(2**63) + 1][c.draw(8)]
    else:
        return edgy_word(c)
    return v % W


def gen_int(c):
    """A signed integer: a sign, then a natural biased to limb edges."""
    negative = c.draw(1) == 1
    n = gen_nat(c)
    return -n if negative else n


GENERATORS = {
    "int": gen_int,
    "nat": gen_nat,
    "word": gen_word,
    "shift": gen_shift,
    "exponent": gen_exponent,
    "base": gen_base,
    "f64any": gen_f64_any,
    # eval's generators used these (eval.py went, #1989; they are common.ts's); registered here since
    # base.py went (#1981), so the case server's `gen` check keeps them equal to common.ts's.
    "f64bits": gen_f64_bits,
    "intnear": gen_int_near,
    "f64print": gen_f64_print,
    "precision": gen_precision,
    "floatlit": gen_float_literal,
    "source": gen_source_text,
    # ast's generators used these too (ast.py went, #1990; they are common.ts's); registered here since
    # syntax.py went (#1983), so the case server's `gen` check keeps them equal to common.ts's.
    "esctext": gen_escape_text,
    "charlit": gen_char_literal,
    "chartext": gen_char_text,
    # check_coverage.py and difftest_test.py's ProgramsTest use M4's programs too; here since eval.py went
    # (#1989), so the case server's `gen` check keeps them equal to common.ts's.
    "m4prog": gen_m4_program,
    # The programs ast's `astprog` mixed (ast.py went, #1990; they are common.ts's), so the case server's
    # `gen` check keeps them equal to common.ts's while this module stays.
    "m4expr": gen_m4_expr,
    "m5prog": gen_m5_program,
    "defprog": gen_def_program,
    "argsprog": gen_args_program,
    "callprog": gen_call_program,
    "nameprog": gen_name_program,
    "genprog": gen_gen_program,
    "m5run": gen_m5_run_program,
    "defrun": gen_def_run_program,
}

# Every name here, for the crates' modules (`from difftest_gens.common import *`).
__all__ = [_name for _name in dir() if not _name.startswith("__")]
