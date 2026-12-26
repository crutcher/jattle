"""Follow-up item 3: an exact model of Julia 1.14.0-rc1's `exp(::Float64)`, built from the intrinsic set
in `pow_model.py` (each operation computed exactly on integers and rounded once to binary64), with each
`muladd` site of `exp_impl` fused or not on its own, and a search over the site choices against rc1.

Transcribed from base/special/exp.jl at v1.14.0-rc1: `exp(x) = exp_impl(x, Val(:ℯ))` (:325-330),
`exp_impl(x::Float64, base)` (:207-231), `expm1b_kernel(::Val{:ℯ}, x)` (:77-80), `table_unpack`
(:178-184), and `evalpoly` (base/math.jl:75-86: Horner, one `muladd` per step).

  exp_model.py gen N SEED > inputs.txt          N lines `xbits`
  exp_model.py search results.txt TABLE [--jobs J]
      results.txt holds `xbits resultbits` lines from exp_julia.jl; TABLE is out/exp_table.txt.
      Prints the mismatches of all 128 site choices, best first, and each site flipped from the best.
  exp_model.py check results.txt TABLE --sites S [--jobs J]
      One choice; prints its mismatches.

The seven sites, by letter (a choice is the string of fused ones; '-' means none fused):
  N  N_float = muladd(x, LogBo256INV, MAGIC_ROUND_CONST)      exp.jl:209
  U  r = muladd(N_float, LogBo256U, x)                       exp.jl:212
  L  r = muladd(N_float, LogBo256L, r)                       exp.jl:213
  2  muladd(r, c3, c2), the innermost Horner step             exp.jl:78-79 (evalpoly)
  1  muladd(r, ., c1)                                         exp.jl:78-79
  0  muladd(r, ., c0), the outermost                          exp.jl:78-79
  S  muladd(jU, kern, jL) in small_part                       exp.jl:216
"""
import math, os, random, sys
from multiprocessing import Pool

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pow_model import add, mul, fma, sub, bits, flt, isnan, MASK64  # noqa: E402

SITES = "NUL210S"
LOGBO256INV = 369.3299304675746          # exp.jl:38
MAGIC = 6.755399441055744e15             # exp.jl:6
LOGBO256U = -0.002707606173999011        # exp.jl:47
LOGBO256L = -6.327543041662719e-14       # exp.jl:50
C = (0.9999999999999912, 0.4999999999999997, 0.1666666857598779, 0.04166666857598777)  # exp.jl:78-79
SUBNORM_EXP = 708.3964185322641          # exp.jl:30
MAX_EXP = 709.7827128933841              # exp.jl:14
MIN_EXP = -745.1332191019412             # exp.jl:22
JU_MASK = MASK64 >> 12
JU_CONST = 0x3FF0000000000000
JL_CONST = 0x3C00000000000000
TABLE = []


def muladd(a, b, c, fused):
    return fma(a, b, c) if fused else add(mul(a, b), c)


def int32(u):
    u &= 0xFFFFFFFF
    return u - (1 << 32) if u >> 31 else u


def finish(x, small_part, k):
    """exp.jl:218-230, after small_part."""
    if not (abs(x) <= SUBNORM_EXP):
        if k <= -53:
            twopk = (((k & MASK64) + 53) & MASK64) << 52
            return mul(flt((twopk + bits(small_part)) & MASK64), 2.0 ** -53)
    twopk = (k << 52) & MASK64
    return flt((twopk + bits(small_part)) & MASK64)


def early(x):
    """exp.jl:218-222: the returns that don't read small_part (None if there is none)."""
    if not (abs(x) <= SUBNORM_EXP):
        if isnan(x):
            return x
        if x >= MAX_EXP:
            return math.inf
        if x <= MIN_EXP:
            return 0.0
    return None


def exp_all(x):
    """exp(x) under every site choice: {choice: result}. Shares the work between choices."""
    e = early(x)
    if e is not None:
        return {None: e}
    out = {}
    for fN in (0, 1):
        nf = muladd(x, LOGBO256INV, MAGIC, fN)
        N = int32(bits(nf))
        nf = sub(nf, MAGIC)
        k = N >> 8
        j = TABLE[(N & 255)]
        jU = flt(JU_CONST | (j & JU_MASK))
        jL = flt(JL_CONST | (j >> 8))
        for fU in (0, 1):
            r1 = muladd(nf, LOGBO256U, x, fU)
            for fL in (0, 1):
                r = muladd(nf, LOGBO256L, r1, fL)
                for f2 in (0, 1):
                    p2 = muladd(r, C[3], C[2], f2)
                    for f1 in (0, 1):
                        p1 = muladd(r, p2, C[1], f1)
                        for f0 in (0, 1):
                            kern = mul(r, muladd(r, p1, C[0], f0))
                            for fS in (0, 1):
                                sp = add(muladd(jU, kern, jL, fS), jU)
                                key = "".join(s for s, f in zip(SITES, (fN, fU, fL, f2, f1, f0, fS)) if f)
                                out[key] = finish(x, sp, k)
    return out


def exp_one(x, sites):
    e = early(x)
    if e is not None:
        return e
    f = {s: s in sites for s in SITES}
    nf = muladd(x, LOGBO256INV, MAGIC, f["N"])
    N = int32(bits(nf))
    nf = sub(nf, MAGIC)
    k = N >> 8
    j = TABLE[N & 255]
    jU, jL = flt(JU_CONST | (j & JU_MASK)), flt(JL_CONST | (j >> 8))
    r = muladd(nf, LOGBO256L, muladd(nf, LOGBO256U, x, f["U"]), f["L"])
    p = muladd(r, C[3], C[2], f["2"])
    p = muladd(r, p, C[1], f["1"])
    kern = mul(r, muladd(r, p, C[0], f["0"]))
    return finish(x, add(muladd(jU, kern, jL, f["S"]), jU), k)


def all_choices():
    out = []
    for m in range(128):
        out.append("".join(s for i, s in enumerate(SITES) if m >> (6 - i) & 1))
    return out


def search_chunk(args):
    lines, table = args
    TABLE[:] = table
    miss = {c: 0 for c in all_choices()}
    nanp = {c: 0 for c in all_choices()}
    examples = {c: [] for c in all_choices()}
    for line in lines:
        xb, rb = line.split()
        x, rb = flt(int(xb)), int(rb)
        res = exp_all(x)
        if None in res:
            mb = bits(res[None])
            if mb != rb:
                for c in miss:
                    miss[c] += 1
                    nanp[c] += isnan(flt(mb)) and isnan(flt(rb))
                    if len(examples[c]) < 5:
                        examples[c].append((int(xb), rb, mb))
            continue
        for c, v in res.items():
            mb = bits(v)
            if mb != rb:
                miss[c] += 1
                nanp[c] += isnan(flt(mb)) and isnan(flt(rb))
                if len(examples[c]) < 5:
                    examples[c].append((int(xb), rb, mb))
    return len(lines), miss, nanp, examples


def load_table(path):
    t = [int(l, 16) for l in open(path).read().split()]
    assert len(t) == 256
    return t


def run_chunks(results, table, jobs):
    lines = open(results).read().splitlines()
    k = max(1, len(lines) // (jobs * 16))
    chunks = [(lines[i:i + k], table) for i in range(0, len(lines), k)]
    total = 0
    miss = {c: 0 for c in all_choices()}
    nanp = {c: 0 for c in all_choices()}
    ex = {c: [] for c in all_choices()}
    with Pool(jobs) as p:
        for t, m, nn, e in p.imap_unordered(search_chunk, chunks):
            total += t
            for c in miss:
                miss[c] += m[c]; nanp[c] += nn[c]
                ex[c] = (ex[c] + e[c])[:5]
    return total, miss, nanp, ex


def show(c):
    return c if c else "-"


def search(results, table, jobs):
    total, miss, nanp, ex = run_chunks(results, table, jobs)
    order = sorted(miss, key=lambda c: (miss[c], -len(c)))
    print("inputs: %d; site choices: %d (sites %s)" % (total, len(miss), SITES))
    print("best ten:")
    for c in order[:10]:
        print("  %-8s mismatches %d (NaN payload only %d)" % (show(c), miss[c], nanp[c]))
    for c in ("", SITES):
        print("  %-8s mismatches %d  (%s)" % (show(c), miss[c], "none fused" if c == "" else "all fused"))
    zero = [c for c in miss if miss[c] == miss[order[0]]]
    need = [s for s in SITES if all(s in c for c in zero)]
    never = [s for s in SITES if all(s not in c for c in zero)]
    free = len(SITES) - len(need) - len(never)
    print("choices with the best count (%d): %d; every one fuses %s and none fuses %s; %s"
          % (miss[order[0]], len(zero), "".join(need) or "-", "".join(never) or "-",
             "every choice of the other %d sites is among them" % free if len(zero) == 2 ** free
             else "not every choice of the other sites is"))
    best = order[0]
    print("each site flipped from the best (%s):" % show(best))
    for s in SITES:
        c = "".join(t for t in SITES if (t in best) != (t == s))
        print("  %s %-9s -> %-8s mismatches %d" % (s, "unfused" if s in best else "fused", show(c), miss[c]))
    for xb, rb, mb in ex[best]:
        print("  example: x=%r (0x%016x) julia 0x%016x model 0x%016x" % (flt(xb), xb, rb, mb))


def check(results, table, sites, jobs):
    total, miss, nanp, ex = run_chunks(results, table, jobs)
    print("model: muladd fused at sites '%s'; inputs: %d; mismatches: %d (NaN payload only %d)"
          % (show(sites), total, miss[sites], nanp[sites]))
    for xb, rb, mb in ex[sites]:
        print("  x=%r (0x%016x) julia 0x%016x model 0x%016x" % (flt(xb), xb, rb, mb))


SPECIAL = [0.0, -0.0, math.inf, -math.inf, flt(0x7FF8000000000000), flt(0xFFF8000000000000),
           flt(0x7FF0000000000001), flt(0x7FF4000000000000), 5e-324, -5e-324, 2.2250738585072014e-308,
           1.7976931348623157e308, -1.7976931348623157e308, 1.0, -1.0, 0.5, 1e-300, -1e-300,
           SUBNORM_EXP, -SUBNORM_EXP, MAX_EXP, MIN_EXP, 709.0, -708.0, -709.0, -720.0, -744.0, -745.0]


def gen(count, seed):
    r = random.Random(seed)
    for _ in range(count):
        u = r.random()
        if u < 0.30:
            x = r.uniform(-746.0, 710.0)          # the whole range, overflow and underflow included
        elif u < 0.45:
            x = r.uniform(-50.0, 50.0)
        elif u < 0.60:
            x = r.choice([1, -1]) * 10.0 ** r.uniform(-20, 0)  # small magnitudes
        elif u < 0.70:
            x = r.uniform(-746.0, -708.0)         # subnormal results: the k <= -53 branch
        elif u < 0.80:                            # x*LogBo256INV near a half-integer: site N decides N
            n = r.randint(-275000, 262000) + 0.5
            x = n / LOGBO256INV
            b = bits(x) + r.randint(-3, 3) if x != 0 else 0
            x = flt(b & MASK64)
        elif u < 0.97:
            x = flt(r.getrandbits(64))
        else:
            x = r.choice(SPECIAL)
        print(bits(x))


if __name__ == "__main__":
    cmd = sys.argv[1]
    jobs = int(sys.argv[sys.argv.index("--jobs") + 1]) if "--jobs" in sys.argv else 4
    if cmd == "gen":
        gen(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == "search":
        search(sys.argv[2], load_table(sys.argv[3]), jobs)
    elif cmd == "check":
        s = sys.argv[sys.argv.index("--sites") + 1]
        check(sys.argv[2], load_table(sys.argv[3]), "" if s == "-" else s, jobs)
