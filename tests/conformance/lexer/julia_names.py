"""Julia's name for each of Verne's token kinds and tree heads, as JuliaSyntax prints them. Used by
tools/python/spec_parse.py and crates/verne/syntax/matchers/names.py.
tools/typescript/lib/julia_names.ts is its TypeScript copy, for classes.ts and spec_lex.ts: change both (a test
compares their tables)."""

NAMES = {
    "BoolLiteral": "Bool", "At": "@", "Comma": ",", "Semicolon": ";", "LBracket": "[", "RBracket": "]",
    "LBrace": "{", "RBrace": "}", "LParen": "(", "RParen": ")", "Question": "?", "Dollar": "$", "Tilde": "~",
    "Eq": "=", "EqEq": "==", "EqEqEq": "===", "PairArrow": "=>", "Not": "!", "NotEq": "!=", "NotEqEq": "!==",
    "Greater": ">", "GreaterEq": ">=", "Supertype": ">:", "RShift": ">>", "URShift": ">>>", "Less": "<",
    "LessEq": "<=", "Subtype": "<:", "LPipe": "<|", "LShift": "<<", "LongLeftArrow": "<--",
    "LongLeftRightArrow": "<-->", "Colon": ":", "ColonColon": "::", "ColonEq": ":=", "Bar": "|", "RPipe": "|>",
    "BarBar": "||", "Amp": "&", "AmpAmp": "&&", "Percent": "%", "Slash": "/", "SlashSlash": "//",
    "Backslash": "\\", "Dot": ".", "Plus": "+", "PlusPlus": "++", "PlusPercent": "+%",
    "MinusPercent": "-%", "StarPercent": "*%", "CharQuote": "'",
    "Minus": "-", "Arrow": "->", "LongArrow": "-->", "Star": "*", "Caret": "^", "CompoundOp": "Operator",
    "ErrorStarStar": "Error**", "Quote": '"', "TripleQuote": '"""', "Backtick": "`", "TripleBacktick": "```",
    "Prime": "'",
}

# Julia 1.14 (#366): most operators are one kind, `Operator`, told apart by a precedence that the
# token carries; a few keep their own kind and carry one too. Verne's kinds keep their names and
# project to these. A suffixed operator is an `Operator` with its base precedence (the projection's
# business, as it needs the text).
OPERATOR = {
    "EqEq": "COMPARISON", "EqEqEq": "COMPARISON", "NotEq": "COMPARISON", "NotEqEq": "COMPARISON",
    "GreaterEq": "COMPARISON", "LessEq": "COMPARISON", "PairArrow": "PAIRARROW", "RShift": "BITSHIFT",
    "URShift": "BITSHIFT", "LShift": "BITSHIFT", "LPipe": "PIPE_LT", "RPipe": "PIPE_GT",
    "LongLeftArrow": "ARROW", "LongLeftRightArrow": "ARROW", "Bar": "PLUS", "Percent": "TIMES",
    "Slash": "TIMES", "Backslash": "TIMES", "SlashSlash": "RATIONAL", "Caret": "POWER",
    "CompoundOp": "COMPOUND_ASSIGN",
}
OWN_PRECEDENCE = {
    "Dollar": "PLUS", "Greater": "COMPARISON", "Less": "COMPARISON", "Colon": "COLON", "Amp": "TIMES",
    "Plus": "PLUS", "PlusPlus": "PLUS", "Minus": "PLUS", "Arrow": "ARROW", "LongArrow": "ARROW",
    "Star": "TIMES", "Prime": "QUOTE", "PlusPercent": "PLUS", "MinusPercent": "PLUS", "StarPercent": "TIMES",
}
# Each kind's text, where it has one: its 1.13 name.
TEXT = dict(NAMES)
for kind in OPERATOR:
    NAMES[kind] = "Operator"


def julia_name(kind):
    if kind.startswith("Kw"):
        return kind[2:].lower()
    return NAMES.get(kind, kind)


def julia_precedence(kind):
    """The precedence that Julia 1.14's token of this kind carries, as `PREC_...`, or ''."""
    p = OPERATOR.get(kind) or OWN_PRECEDENCE.get(kind)
    return f"PREC_{p}" if p else ""


def julia_text(kind):
    """The text of a kind's token, where it has one (an operator's or a delimiter's), or its name."""
    if kind.startswith("Kw"):
        return kind[2:].lower()
    return TEXT.get(kind, kind)


# The eleven operators outside ASCII that keep a kind of their own in Julia 1.14; the others are
# `Operator`s (crates/verne/syntax/matchers/src/julia.rt has the same rule).
OWN_POINTS = {0x2208, 0x22c6, 0x00b1, 0x2213, 0x00ac, 0x221a, 0x221b, 0x221c, 0x2254, 0x2a74, 0x2255}


def julia_token_name(kind, point, text):
    """A token's name in Julia 1.14, from its Verne kind (and code point) and its text (bytes): an
    operator outside ASCII without a kind of its own, a compound assignment's operator (but `+%`,
    `-%` and `*%`), and any operator with a suffix are `Operator`s."""
    if kind == "UnicodeOperator":
        return chr(point) if point in OWN_POINTS and text == chr(point).encode() else "Operator"
    if kind == "CompoundOp":
        return text.decode() if text in (b"+%", b"-%", b"*%") else "Operator"
    base = julia_text(kind)
    if base and not base[0].isalnum() and len(text) > len(base.encode()) and text.startswith(base.encode()):
        return "Operator"
    return julia_name(kind)


# Julia's name for each tree head (`Head` in crates/verne/syntax/src/tree.rt) whose name isn't its
# Verne name in lower case, as JuliaSyntax's `untokenize` prints it.
HEAD_NAMES = {
    "StringLit": "string", "Cmdstring": "cmdstring", "CharLit": "char", "MacroName": "macro_name",
    "TypedHcat": "typed_hcat", "TypedVcat": "typed_vcat", "TypedNcat": "typed_ncat",
    "TypedComprehension": "typed_comprehension", "DotEq": ".=", "DotOpEq": ".op=", "DotAndAnd": ".&&",
    "DotOrOr": ".||", "DotPrime": ".'", "StrMacroName": "StrMacroName", "CmdMacroName": "CmdMacroName",
    "Placeholder": "Placeholder", "Error": "error", "ErrorInvalidEscapeSequence": "ErrorInvalidEscapeSequence",
    "ErrorNumericOverflow": "ErrorNumericOverflow", "ErrorOverLongCharacter": "ErrorOverLongCharacter",
    "Tombstone": "TOMBSTONE", "OpEq": "op=", "DotsIdentifier": "DotsIdentifier", "Splat": "...",
}


def julia_head_name(head):
    """A tree head's name in Julia, from its Verne name."""
    return HEAD_NAMES.get(head, head.lower())
