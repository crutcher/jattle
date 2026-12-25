"""A backtracking, priority-ordered regex matcher for the subset of PCRE2 that Julia's Base uses, as
Julia compiles it (UTF | MATCH_INVALID_UTF | ALT_BSUX | UCP, plus the flags i, m, s, x and a).

A prototype for the review of RFC 09: plain Python, written for clarity, not speed. It is the
"plain function first" that a Rattle spec would state: a pattern parses to a tree or is refused, and a
match is a search over start positions with a continuation-passing backtracker that counts steps.

Results of `search`: None (no match), (start, end, captures) with indices into the subject's code
points (bytes under `a`), or an exception: Unsupported (outside the subset), PatternError (a pattern
PCRE2 would reject; its message isn't reproduced) or Budget (out of steps, which RFC 09 says must be
"not supported", never an invented answer).
"""

import sys
import unicodedata

sys.setrecursionlimit(200000)


class Unsupported(Exception):
    pass


class PatternError(Exception):
    pass


class Budget(Exception):
    pass


HSPACE = {0x09, 0x20, 0xA0, 0x1680, 0x180E, 0x202F, 0x205F, 0x3000, *range(0x2000, 0x200B)}
VSPACE = {0x0A, 0x0B, 0x0C, 0x0D, 0x85, 0x2028, 0x2029}


def category(c):
    return unicodedata.category(chr(c)) if c < 0x110000 else "Cn"


def is_digit(c, ucp):
    return category(c) == "Nd" if ucp else 0x30 <= c <= 0x39


def is_word(c, ucp):
    if ucp:  # PCRE2 10.43 and later: \p{L}, \p{N}, \p{Mn} or \p{Pc}
        g = category(c)
        return g[0] in "LN" or g in ("Mn", "Pc")
    return c == 0x5F or 0x30 <= c <= 0x39 or 0x41 <= c <= 0x5A or 0x61 <= c <= 0x7A


def is_space(c, ucp):
    if ucp:  # \p{Z}, \h or \v
        return category(c)[0] == "Z" or c in HSPACE or c in VSPACE
    return c in (0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20)


_CASE_CLASSES = None


def others(c, utf):
    """Every character that matches c caselessly, c included: simple case folding under UTF, ASCII
    letters only without it (PCRE2's default tables)."""
    global _CASE_CLASSES
    if not utf:
        if 0x41 <= c <= 0x5A:
            return {c, c + 32}
        if 0x61 <= c <= 0x7A:
            return {c, c - 32}
        return {c}
    if _CASE_CLASSES is None:
        _CASE_CLASSES = {}
        for d in range(0x110000):
            if 0xD800 <= d <= 0xDFFF:
                continue
            _CASE_CLASSES.setdefault(fold(d), set()).add(d)
    return _CASE_CLASSES.get(fold(c), {c})


def fold(d):
    ch = chr(d)
    for f in (str.casefold, str.lower):
        t = f(ch)
        if len(t) == 1:
            return ord(t)
    return d


# The tree. Nodes are tuples:
#   ("char", c, icase)  ("any", dotall)  ("class", items, negated, icase)  ("seq", [nodes])
#   ("alt", [nodes])  ("group", index or None, node)  ("rep", node, lo, hi or None, greedy)
#   ("bol", multiline)  ("eol", multiline)  ("A",)  ("z",)  ("Z",)  ("b", negated)
#   ("look", behind, negated, node, width)
# Class items: ("range", lo, hi) or ("esc", letter) for \d \D \w \W \s \S.


class Parser:
    def __init__(self, pattern, flags):
        self.utf = "a" not in flags
        self.ucp = self.utf
        self.p = [ord(ch) for ch in pattern] if self.utf else list(pattern.encode("utf-8"))
        self.i = 0
        self.ngroups = 0
        self.names = {}
        self.features = set()
        self.start_flags = frozenset(f for f in flags if f in "imsx")

    def peek(self, k=0):
        j = self.i + k
        return self.p[j] if j < len(self.p) else None

    def eat(self, s):
        cs = [ord(ch) for ch in s]
        if self.p[self.i:self.i + len(cs)] == cs:
            self.i += len(cs)
            return True
        return False

    def skip_x(self, flags):
        if "x" not in flags:
            return
        while self.i < len(self.p):
            c = self.p[self.i]
            if c in (0x20, 0x09, 0x0A, 0x0B, 0x0C, 0x0D):
                self.i += 1
            elif c == ord("#"):
                while self.i < len(self.p) and self.p[self.i] != 0x0A:
                    self.i += 1
            else:
                break

    def parse(self):
        node = self.alt([set(self.start_flags)])
        if self.i < len(self.p):
            raise PatternError("unmatched closing parenthesis")
        return node

    def alt(self, box):
        branches = [self.seq(box)]
        while self.peek() == ord("|"):
            self.i += 1
            self.features.add("alternation")
            branches.append(self.seq(box))
        return branches[0] if len(branches) == 1 else ("alt", branches)

    def seq(self, box):
        items = []
        while True:
            self.skip_x(box[0])
            c = self.peek()
            if c is None or c == ord("|") or c == ord(")"):
                return ("seq", items)
            atom = self.atom(box)
            if atom is None:
                continue
            self.skip_x(box[0])
            items.append(self.quantified(atom, box))

    def quantified(self, atom, box):
        c = self.peek()
        lo = hi = None
        if c == ord("*"):
            lo, hi = 0, None
            self.i += 1
        elif c == ord("+"):
            lo, hi = 1, None
            self.i += 1
        elif c == ord("?"):
            lo, hi = 0, 1
            self.i += 1
        elif c == ord("{"):
            q = self.counted()
            if q is None:
                return atom
            lo, hi = q
        else:
            return atom
        if atom[0] in ("bol", "eol", "A", "z", "Z", "b"):
            raise PatternError("quantifier does not follow a repeatable item")
        greedy = True
        self.skip_x(box[0])  # free spacing reaches between a quantifier and its ? or +
        if self.peek() == ord("?"):
            self.i += 1
            greedy = False
            self.features.add("lazy quantifier")
        elif self.peek() == ord("+"):
            raise Unsupported("possessive quantifier")
        self.features.add("counted repeat" if c == ord("{") else "quantifier")
        if hi is not None and lo > hi:
            raise PatternError("numbers out of order in {} quantifier")
        return ("rep", atom, lo, hi, greedy)

    def counted(self):
        # {n}, {n,}, {n,m}, and since PCRE2 10.43 {,m}; anything else is a literal "{".
        j = self.i + 1
        n, j = self._digits(j)
        comma = j < len(self.p) and self.p[j] == ord(",")
        m = None
        if comma:
            m, j = self._digits(j + 1)
        if j >= len(self.p) or self.p[j] != ord("}") or (n is None and m is None):
            return None
        self.i = j + 1
        lo = n if n is not None else 0
        hi = (m if comma else n)
        return lo, hi

    def _digits(self, j):
        k = j
        while k < len(self.p) and 0x30 <= self.p[k] <= 0x39:
            k += 1
        return (int("".join(map(chr, self.p[j:k]))) if k > j else None), k

    def atom(self, box):
        flags = box[0]
        c = self.p[self.i]
        if c == ord("("):
            return self.group(box)
        if c == ord("["):
            self.i += 1
            self.features.add("class")
            return self.klass(flags)
        if c == ord("."):
            self.i += 1
            self.features.add("dot")
            return ("any", "s" in flags)
        if c == ord("^"):
            self.i += 1
            self.features.add("anchor ^ $")
            return ("bol", "m" in flags)
        if c == ord("$"):
            self.i += 1
            self.features.add("anchor ^ $")
            return ("eol", "m" in flags)
        if c in (ord("*"), ord("+"), ord("?")):
            raise PatternError("quantifier does not follow a repeatable item")
        if c == ord("{"):
            save = self.i
            if self.counted() is not None:
                raise PatternError("quantifier does not follow a repeatable item")
            self.i = save
        if c == ord("\\"):
            return self.escape(flags)
        self.i += 1
        return ("char", c, "i" in flags)

    def group(self, box):
        self.i += 1
        if self.eat("*"):
            raise Unsupported("backtracking verb or (*UTF)/(*UCP)")
        if not self.eat("?"):
            self.ngroups += 1
            idx = self.ngroups
            self.features.add("capture")
            return self.close(("group", idx, None), box)
        if self.eat(":"):
            self.features.add("non-capturing group")
            return self.close(("group", None, None), box)
        if self.eat("#"):
            while self.peek() is not None and self.peek() != ord(")"):
                self.i += 1
            self.i += 1
            return None
        if self.eat("<=") or self.eat("<!"):
            negated = self.p[self.i - 1] == ord("!")
            self.features.add("lookbehind")
            return self.close(("look", True, negated, None, None), box)
        if self.eat("=") or self.eat("!"):
            negated = self.p[self.i - 1] == ord("!")
            self.features.add("lookahead")
            return self.close(("look", False, negated, None, None), box)
        if self.eat("P<") or self.eat("<") or self.eat("'"):
            end = ord(">") if self.p[self.i - 1] == ord("<") else ord("'")
            j = self.i
            while self.peek() is not None and self.peek() != end:
                self.i += 1
            name = "".join(map(chr, self.p[j:self.i]))
            self.i += 1
            self.ngroups += 1
            self.names[name] = self.ngroups
            self.features.add("named capture")
            return self.close(("group", self.ngroups, None), box)
        if self.peek() in (ord(">"), ord("|"), ord("("), ord("R"), ord("&")) or (
                self.peek() is not None and (0x30 <= self.peek() <= 0x39 or self.peek() in (ord("+"), ord("P")))):
            what = {ord(">"): "atomic group", ord("|"): "branch reset", ord("("): "conditional"}.get(
                self.peek(), "recursion or subroutine call")
            raise Unsupported(what)
        # Option setting: (?imsx-imsx) for the rest of the group, or (?imsx-imsx: ... ).
        on, off, neg = set(), set(), False
        while self.peek() is not None and chr(self.peek()) in "imsxn-^":
            ch = chr(self.peek())
            self.i += 1
            if ch == "-":
                neg = True
            elif ch in "n^":
                raise Unsupported("option (?" + ch + ")")
            else:
                (off if neg else on).add(ch)
        self.features.add("inline option")
        if self.eat(")"):
            box[0] = (box[0] | on) - off
            return None
        if self.eat(":"):
            inner = [(box[0] | on) - off]
            node = self.alt(inner)
            if not self.eat(")"):
                raise PatternError("missing closing parenthesis")
            return ("group", None, node)
        raise PatternError("unrecognized character after (? or (?-")

    def close(self, shell, box):
        inner = [set(box[0])]
        node = self.alt(inner)
        if not self.eat(")"):
            raise PatternError("missing closing parenthesis")
        if shell[0] == "look":
            lo, hi = width(node)
            if shell[1]:
                if hi is None:
                    raise PatternError("length of lookbehind assertion is not limited")
                if lo != hi:
                    self.features.add("variable-width lookbehind")
            return ("look", shell[1], shell[2], node, (lo, hi))
        return ("group", shell[1], node)

    def hexdigits(self, n):
        s = self.p[self.i:self.i + n]
        if len(s) == n and all(chr(c) in "0123456789abcdefABCDEF" for c in s):
            self.i += n
            return int("".join(map(chr, s)), 16)
        return None

    def escape(self, flags, in_class=False):
        self.i += 1
        c = self.peek()
        if c is None:
            raise PatternError("\\ at end of pattern")
        ch = chr(c)
        self.i += 1
        if ch in "dDwWsS":
            self.features.add("\\d \\w \\s")
            item = ("esc", ch)
            return item if in_class else ("class", [item], False, False)
        if not in_class:
            if ch in "bB":
                self.features.add("\\b")
                return ("b", ch == "B")
            if ch == "A":
                self.features.add("\\A \\z \\Z")
                return ("A",)
            if ch == "z":
                self.features.add("\\A \\z \\Z")
                return ("z",)
            if ch == "Z":
                self.features.add("\\A \\z \\Z")
                return ("Z",)
            if "1" <= ch <= "9":
                raise Unsupported("backreference")
            if ch in "kg":
                raise Unsupported("backreference")
            if ch == "Q":
                j = self.i
                while self.i < len(self.p) and not (self.p[self.i] == ord("\\") and self.peek(1) == ord("E")):
                    self.i += 1
                lits = self.p[j:self.i]
                self.i = min(self.i + 2, len(self.p))
                return ("seq", [("char", x, "i" in flags) for x in lits])
            if ch == "E":
                return None
        elif ch == "b":
            return self.lit(0x08, flags, in_class)
        if ch in "pPXRhHvVNKCG":
            raise Unsupported("\\" + ch)
        simple = {"t": 0x09, "n": 0x0A, "r": 0x0D, "f": 0x0C, "e": 0x1B, "a": 0x07}
        if ch in simple:
            return self.lit(simple[ch], flags, in_class)
        if ch == "x":  # ALT_BSUX: exactly two hex digits, else a literal x
            v = self.hexdigits(2)
            self.features.add("\\x \\u escape")
            return self.lit(ord("x") if v is None else v, flags, in_class)
        if ch == "u":  # ALT_BSUX: exactly four hex digits, else a literal u
            v = self.hexdigits(4)
            self.features.add("\\x \\u escape")
            return self.lit(ord("u") if v is None else v, flags, in_class)
        if ch == "U":
            return self.lit(ord("U"), flags, in_class)
        if ch == "0":
            j = self.i
            while self.i < len(self.p) and self.i - j < 2 and 0x30 <= self.p[self.i] <= 0x37:
                self.i += 1
            return self.lit(int("0" + "".join(map(chr, self.p[j:self.i])), 8), flags, in_class)
        if ch.isalnum() and c < 128:
            raise PatternError("unrecognized character follows \\")
        return self.lit(c, flags, in_class)

    def lit(self, c, flags, in_class):
        return ("range", c, c) if in_class else ("char", c, "i" in flags)

    def klass(self, flags):
        negated = False
        if self.peek() == ord("^"):
            negated = True
            self.i += 1
        items = []
        first = True
        while True:
            c = self.peek()
            if c is None:
                raise PatternError("missing terminating ] for character class")
            if c == ord("]") and not first:
                self.i += 1
                break
            first = False
            if c == ord("[") and self.peek(1) == ord(":"):
                raise Unsupported("POSIX class")
            if c == ord("\\"):
                item = self.escape(flags, in_class=True)
            else:
                self.i += 1
                item = ("range", c, c)
            if item[0] == "range" and self.peek() == ord("-") and self.peek(1) not in (None, ord("]")):
                self.i += 1
                if self.peek() == ord("\\"):
                    hi = self.escape(flags, in_class=True)
                    if hi[0] != "range":
                        items += [item, ("range", 0x2D, 0x2D), hi]
                        continue
                else:
                    hi = ("range", self.peek(), self.peek())
                    self.i += 1
                if hi[1] < item[1]:
                    raise PatternError("range out of order in character class")
                item = ("range", item[1], hi[1])
            items.append(item)
        return ("class", items, negated, "i" in flags)


def width(node):
    """The least and most characters a node can match (most None when unbounded)."""
    k = node[0]
    if k in ("char", "any", "class"):
        return 1, 1
    if k in ("bol", "eol", "A", "z", "Z", "b", "look"):
        return 0, 0
    if k == "seq":
        lo = hi = 0
        for n in node[1]:
            a, b = width(n)
            lo += a
            hi = None if hi is None or b is None else hi + b
        return lo, hi
    if k == "alt":
        ws = [width(n) for n in node[1]]
        return min(a for a, _ in ws), (None if any(b is None for _, b in ws) else max(b for _, b in ws))
    if k == "group":
        return width(node[2])
    if k == "rep":
        a, b = width(node[1])
        return a * node[2], (None if node[3] is None or b is None else b * node[3])
    raise AssertionError(k)


class Matcher:
    def __init__(self, pattern, flags, budget=10 ** 6):
        p = Parser(pattern, flags)
        self.root = p.parse()
        self.ngroups = p.ngroups
        self.names = p.names
        self.features = p.features
        self.utf = p.utf
        self.ucp = p.ucp
        self.budget = budget
        self.steps = 0

    def in_class(self, node, c):
        _, items, negated, icase = node
        cs = others(c, self.utf) if icase else (c,)
        hit = any(self.item(it, d) for d in cs for it in items)
        return hit != negated

    def item(self, it, c):
        if it[0] == "range":
            return it[1] <= c <= it[2]
        e = it[1]
        f = {"d": is_digit, "w": is_word, "s": is_space}[e.lower()]
        return f(c, self.ucp) != e.isupper()

    def m(self, node, s, i, caps, k):
        self.steps += 1
        if self.steps > self.budget:
            raise Budget()
        kind = node[0]
        n = len(s)
        if kind == "char":
            if i < n and (s[i] == node[1] or (node[2] and s[i] in others(node[1], self.utf))):
                return k(i + 1, caps)
            return None
        if kind == "any":
            if i < n and (node[1] or s[i] != 0x0A):
                return k(i + 1, caps)
            return None
        if kind == "class":
            if i < n and self.in_class(node, s[i]):
                return k(i + 1, caps)
            return None
        if kind == "seq":
            return self.seq(node[1], 0, s, i, caps, k)
        if kind == "alt":
            for b in node[1]:
                r = self.m(b, s, i, caps, k)
                if r is not None:
                    return r
            return None
        if kind == "group":
            idx = node[1]
            if idx is None:
                return self.m(node[2], s, i, caps, k)
            return self.m(node[2], s, i, caps,
                          lambda j, c: k(j, c[:idx] + ((i, j),) + c[idx + 1:]))
        if kind == "rep":
            return self.rep(node, 0, s, i, caps, k)
        if kind == "bol":
            ok = i == 0 or (node[1] and s[i - 1] == 0x0A and i < n)
            return k(i, caps) if ok else None
        if kind == "eol":
            ok = i == n or (s[i] == 0x0A and (node[1] or i == n - 1))
            return k(i, caps) if ok else None
        if kind == "A":
            return k(i, caps) if i == 0 else None
        if kind == "z":
            return k(i, caps) if i == n else None
        if kind == "Z":
            return k(i, caps) if i == n or (i == n - 1 and s[i] == 0x0A) else None
        if kind == "b":
            before = i > 0 and is_word(s[i - 1], self.ucp)
            after = i < n and is_word(s[i], self.ucp)
            return k(i, caps) if (before != after) != node[1] else None
        if kind == "look":
            _, behind, negated, inner, (lo, hi) = node
            found = None
            if behind:
                for w in range(hi, lo - 1, -1):
                    if i - w >= 0:
                        found = self.m(inner, s, i - w, caps, lambda j, c: c if j == i else None)
                        if found is not None:
                            break
            else:
                found = self.m(inner, s, i, caps, lambda j, c: c)
            if negated:
                return k(i, caps) if found is None else None
            return k(i, found) if found is not None else None
        raise AssertionError(kind)

    def seq(self, items, x, s, i, caps, k):
        if x == len(items):
            return k(i, caps)
        return self.m(items[x], s, i, caps, lambda j, c: self.seq(items, x + 1, s, j, c, k))

    def rep(self, node, count, s, i, caps, k):
        _, inner, lo, hi, greedy = node
        again = lambda j, c: self.rep(node, count + 1, s, j, c, k)
        if count < lo:  # a mandatory copy
            return self.m(inner, s, i, caps, again)
        if hi is not None:  # an optional copy, nested in the one before: X{0,2} is (?:X(?:X)?)?
            if count >= hi:
                return k(i, caps)
            if greedy:
                r = self.m(inner, s, i, caps, again)
                return r if r is not None else k(i, caps)
            r = k(i, caps)
            return r if r is not None else self.m(inner, s, i, caps, again)

        def after(j, c):  # the unbounded loop: an empty iteration ends it (PCRE2)
            return k(j, c) if j == i else again(j, c)

        if greedy:
            r = self.m(inner, s, i, caps, after)
            return r if r is not None else k(i, caps)
        r = k(i, caps)
        return r if r is not None else self.m(inner, s, i, caps, after)

    def search(self, text):
        """The first match, leftmost, in priority order: (start, end, captures) over the subject's
        code points (bytes under `a`), or None."""
        s = [ord(ch) for ch in text] if self.utf else list(text.encode("utf-8"))
        caps0 = (None,) * (self.ngroups + 1)
        self.steps = 0
        for start in range(len(s) + 1):
            r = self.m(self.root, s, start, caps0, lambda j, c: (j, c))
            if r is not None:
                end, caps = r
                return start, end, caps[1:]
        return None
