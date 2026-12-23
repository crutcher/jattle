"""The cheap Char check of RFC 09: does a Char in Julia's layout, cut from a string's bytes at the
boundaries that Verne's utf8::decode finds, equal Julia's Char? And does utf8::Decoded alone keep
distinct invalid characters apart?

Usage: python3 check.py <julia command> [n]
"""
import collections, os, random, shlex, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))


# A line-for-line port of crates/util/utf8/src/lib.rt at 7f00e9a (decode and its helpers).
def is_continuation(b): return 128 <= b <= 191
def wanted(c): return 1 if 192 <= c <= 223 else 2 if 224 <= c <= 239 else 3 if 240 <= c <= 247 else 0
def lead_bits(c): return c - 192 if 192 <= c <= 223 else c - 224 if 224 <= c <= 239 else c - 240 if c >= 240 else 0
def continuations(n, rest):
    k = 0
    while k < n and k < len(rest) and is_continuation(rest[k]):
        k += 1
    return k
def accumulate(lead, n, rest):
    v = lead
    for k in range(n):
        v = v * 64 + rest[k] % 64
    return v
def least(n): return 128 if n == 1 else 2048 if n == 2 else 65536
def is_scalar(p): return not (55296 <= p <= 57343) and p <= 1114111
def decode(c, rest):
    if c < 128:
        return (1, True, c)
    w = wanted(c)
    if w == 0:
        return (1, False, 0)
    n = continuations(w, rest)
    p = accumulate(lead_bits(c), n, rest)
    return (n + 1, n == w and least(n) <= p and is_scalar(p), p)


def chars(bs):
    """(offset, width, Julia-layout u32, valid) for each character, by utf8::decode's widths."""
    out, i = [], 0
    while i < len(bs):
        width, valid, point = decode(bs[i], bs[i + 1:])
        u = int.from_bytes(bs[i:i + width] + b"\0" * (4 - width), "big")  # bytes, left-aligned
        out.append((i, width, u, valid, (width, valid, point)))
        i += width
    return out


def main():
    julia = shlex.split(sys.argv[1])
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
    rng = random.Random(744)
    # Bytes chosen to hit every class: ASCII, continuations, every lead, overlong and surrogate
    # leads, F5-FF; plus every 1- and 2-byte string, and all 3-byte strings from a smaller set.
    pool = [0x00, 0x41, 0x7F, 0x80, 0x8F, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF, 0xE0, 0xED, 0xEF,
            0xF0, 0xF4, 0xF5, 0xF7, 0xF8, 0xFF]
    strings = [bytes([a]) for a in range(256)] + [bytes([a, b]) for a in range(256) for b in pool]
    strings += [bytes([a, b, c]) for a in pool for b in pool for c in pool]
    strings += [bytes(rng.choice(pool) if rng.random() < 0.8 else rng.randrange(256)
                      for _ in range(rng.randint(1, 12))) for _ in range(n)]
    with open(os.path.join(HERE, "strings.hex"), "w") as io:
        for s in strings:
            io.write(s.hex() + "\n")
    subprocess.run(julia + [os.path.join(HERE, "chars.jl"), os.path.join(HERE, "strings.hex"),
                            os.path.join(HERE, "julia.tsv")], check=True)
    agree = bad = 0
    collide = collections.defaultdict(set)
    examples = []
    for line in open(os.path.join(HERE, "julia.tsv")):
        h, length, valid_s, parts = (line.rstrip("\n").split("\t") + [""])[:4]
        bs = bytes.fromhex(h)
        theirs = [tuple(int(x, 16) if k == 2 else int(x) for k, x in enumerate(p.split(":")))
                  for p in parts.split(" ") if p]
        mine = chars(bs)
        ok = [(o, w, u, int(v)) for o, w, u, v, _ in mine] == theirs and len(mine) == int(length) \
            and all(v for *_, v, _ in mine) == bool(int(valid_s))
        if ok:
            agree += 1
        else:
            bad += 1
            if len(examples) < 10:
                examples.append((h, mine, theirs))
        for o, w, u, v, d in mine:
            collide[d].add(u)
    lossy = {d: us for d, us in collide.items() if len(us) > 1}
    print("strings: %d; segmentation, Char value and validity agree with Julia: %d; differ: %d"
          % (agree + bad, agree, bad))
    for ex in examples:
        print("  differs:", ex)
    print("distinct Julia Chars seen: %d; utf8::Decoded values that stand for more than one: %d"
          % (sum(len(us) for us in collide.values()), len(lossy)))
    for d, us in sorted(lossy.items())[:6]:
        print("  Decoded%r stands for %s" % (d, ", ".join("'%s'" % "".join("\\x%02x" % b for b in
              u.to_bytes(4, "big")[:d[0]]) for u in sorted(us)[:4])))


if __name__ == "__main__":
    main()
