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
    "Backslash": "\\", "Dot": ".", "DotDot": "..", "DotDotDot": "...", "Plus": "+", "PlusPlus": "++",
    "Minus": "-", "Arrow": "->", "LongArrow": "-->", "Star": "*", "Caret": "^", "OpEq": "op=",
    "ErrorStarStar": "Error**", "Quote": '"', "TripleQuote": '"""', "Backtick": "`", "TripleBacktick": "```",
    "Prime": "'",
}

def julia_name(kind):
    if kind.startswith("Kw"):
        return kind[2:].lower()
    return NAMES.get(kind, kind)
