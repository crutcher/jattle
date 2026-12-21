"""Julia's name for each of Jattle's token kinds, as JuliaSyntax prints them. Used by
tools/spec_lex.py, tools/classes.py, tools/spec_parse.py and
crates/syntax/matchers/names.py."""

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
# token carries; a few keep their own kind and carry one too. Jattle's kinds keep their names and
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
