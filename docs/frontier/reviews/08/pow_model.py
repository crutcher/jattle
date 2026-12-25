"""RFC 08 review, experiment piece 2: an exact model of Julia 1.14.0-rc1's `^(::Float64, ::Integer)`
for exponents in the power-by-squaring range (-2^12 <= n <= 3*2^13), built only from the RFC's
intrinsic set, each operation computed exactly on integers and rounded once to binary64
(round-to-nearest-even, subnormals, overflow to Inf, IEEE signed zeros, x86 NaN rules).

Transcribed from base/special/pow.jl:58-70 and :124-152 and base/floatfuncs.jl:362-388 at v1.14.0-rc1.

  pow_model.py gen N SEED > inputs.txt       N lines `xbits n`
  pow_model.py check results.txt [--nofma | --sites LEF] [--jobs J]
      results.txt holds `xbits n resultbits` lines from pow_julia.jl; prints the mismatches.

Profile semantics (default): muladd = fma (fused), have_fma = true, so two_mul is (x*y, fma(x,y,-x*y)).
--sites picks which of pow_body's three muladds are fused (L loop, E after the loop, F final; '-' none).
--nofma models `-C x86-64`: muladd = round(round(a*b)+c) and two_mul's split-based fallback.
"""
import math, random, struct, sys
from multiprocessing import Pool

MASK64 = (1 << 64) - 1
QNAN_BIT = 1 << 51
DEFAULT_NAN = 0xFFF8000000000000  # x86's default NaN, as base/specs/Float64.antt builds it


def bits(x):
    return struct.unpack('<Q', struct.pack('<d', x))[0]


def flt(b):
    return struct.unpack('<d', struct.pack('<Q', b & MASK64))[0]


def signbit(x):
    return bits(x) >> 63


def isnan(x):
    return x != x


def isinf(x):
    return x in (math.inf, -math.inf)


def isfinite(x):
    return not isnan(x) and not isinf(x)


def zero(neg):
    return -0.0 if neg else 0.0


def inf(neg):
    return -math.inf if neg else math.inf


# NaNs: x86 SSE returns the first NaN operand, quieted; an invalid operation returns DEFAULT_NAN.
# A NaN is carried as its bit pattern in a float; Python keeps NaN payloads through struct.
def nan_result(*ops):
    for o in ops:
        if isnan(o):
            return flt(bits(o) | QNAN_BIT)
    return flt(DEFAULT_NAN)


def dyadic(x):
    """finite float -> (m, e), x == m * 2**e exactly."""
    if x == 0:
        return 0, 0
    m, e = math.frexp(x)
    return int(m * (1 << 53)), e - 53


def round_dyadic(m, e, neg_if_zero):
    """Round m * 2**e to binary64, ties to even. neg_if_zero gives the sign of an exact zero."""
    if m == 0:
        return zero(neg_if_zero)
    neg = m < 0
    a = -m if neg else m
    E = a.bit_length() - 1 + e            # 2**E <= value < 2**(E+1)
    q = max(E, -1022) - 52                 # exponent of the last place
    if e >= q:
        mant = a << (e - q)
    else:
        s = q - e
        mant = a >> s
        rem = a & ((1 << s) - 1)
        half = 1 << (s - 1)
        if rem > half or (rem == half and (mant & 1)):
            mant += 1
    if mant == 0:
        return zero(neg)                   # underflow to zero keeps the exact result's sign
    if mant.bit_length() + q > 1024:
        return inf(neg)
    r = math.ldexp(mant, q)
    return -r if neg else r


def round_rational(num, den):
    """Round num/den (den > 0, num != 0) to binary64, ties to even."""
    neg = num < 0
    a = -num if neg else num
    b = den
    E = a.bit_length() - b.bit_length()
    if (a << max(0, -E)) < (b << max(0, E)):
        E -= 1
    q = max(E, -1022) - 52
    N = a << max(0, -q)
    D = b << max(0, q)
    mant, rem = divmod(N, D)
    if 2 * rem > D or (2 * rem == D and (mant & 1)):
        mant += 1
    if mant == 0:
        return zero(neg)
    if mant.bit_length() + q > 1024:
        return inf(neg)
    r = math.ldexp(mant, q)
    return -r if neg else r


# ---- the intrinsic set ------------------------------------------------------------------------

def mul(x, y):
    if isnan(x) or isnan(y):
        return nan_result(x, y)
    if isinf(x) or isinf(y):
        if x == 0 or y == 0:
            return nan_result()
        return inf(signbit(x) ^ signbit(y))
    mx, ex = dyadic(x)
    my, ey = dyadic(y)
    return round_dyadic(mx * my, ex + ey, signbit(x) ^ signbit(y))


def add(x, y):
    if isnan(x) or isnan(y):
        return nan_result(x, y)
    if isinf(x) and isinf(y):
        return x if signbit(x) == signbit(y) else nan_result()
    if isinf(x):
        return x
    if isinf(y):
        return y
    mx, ex = dyadic(x)
    my, ey = dyadic(y)
    e = min(ex, ey)
    m = (mx << (ex - e)) + (my << (ey - e))
    return round_dyadic(m, e, bool(signbit(x) and signbit(y)))   # exact zero: -0 only for -0 + -0


def neg(x):
    return flt(bits(x) ^ (1 << 63))


def sub(x, y):
    if isnan(y):
        return nan_result(x, y)
    return add(x, neg(y)) if not isnan(x) else nan_result(x, y)


def div(x, y):
    if isnan(x) or isnan(y):
        return nan_result(x, y)
    s = signbit(x) ^ signbit(y)
    if isinf(x):
        return nan_result() if isinf(y) else inf(s)
    if isinf(y):
        return zero(s)
    if y == 0:
        return nan_result() if x == 0 else inf(s)
    if x == 0:
        return zero(s)
    mx, ex = dyadic(x)
    my, ey = dyadic(y)
    # x/y = mx/my * 2**(ex-ey)
    num, den = mx, my
    if den < 0:
        num, den = -num, -den
    sh = ex - ey
    if sh >= 0:
        num <<= sh
    else:
        den <<= -sh
    return round_rational(num, den)


def fma(a, b, c):
    if isnan(a) or isnan(b) or isnan(c):
        return nan_result(a, b, c)
    if isinf(a) or isinf(b):
        if a == 0 or b == 0:
            return nan_result()
        p = inf(signbit(a) ^ signbit(b))
        if isinf(c) and signbit(c) != signbit(p):
            return nan_result()
        return p
    if isinf(c):
        return c
    ma, ea = dyadic(a)
    mb, eb = dyadic(b)
    mc, ec = dyadic(c)
    mp, ep = ma * mb, ea + eb
    e = min(ep, ec)
    m = (mp << (ep - e)) + (mc << (ec - e))
    pneg = signbit(a) ^ signbit(b)
    return round_dyadic(m, e, bool(pneg and signbit(c)))


def truncbits(x, nb):
    return flt(bits(x) & ((MASK64 << nb) & MASK64))


# ---- Julia's code, transcribed ------------------------------------------------------------------

class Ops:
    """fused: have_fma, so two_mul uses fma. sites: which of pow_body's three muladds are fused,
    'L' (in the loop, pow.jl:140), 'E' (after it, :149), 'F' (the final one, :151)."""
    def __init__(self, fused, sites="LEF"):
        self.fused = fused
        self.sites = sites if fused else ""

    def muladd(self, a, b, c, site):
        return fma(a, b, c) if site in self.sites else add(mul(a, b), c)

    def two_mul(self, x, y):
        if self.fused:                                   # floatfuncs.jl:377-380, have_fma true
            xy = mul(x, y)
            return xy, fma(x, y, neg(xy))
        # floatfuncs.jl:381-387, the split-based fallback
        xhi, xlo = self.splitbits(x)
        yhi, ylo = self.splitbits(y)
        xy = mul(x, y)
        ylohi, ylolo = self.splitbits(ylo)
        t = sub(sub(sub(xy, mul(xhi, yhi)), mul(xlo, yhi)), mul(xhi, ylo))
        xylo = add(sub(mul(xlo, ylohi), t), mul(ylolo, xlo))
        return xy, xylo

    @staticmethod
    def splitbits(x):                                    # floatfuncs.jl:363-367
        hi = truncbits(x, 27)
        return hi, sub(x, hi)

    def pow_body(self, x, n):                            # pow.jl:126-152
        y = 1.0
        xnlo = 0.0
        ynlo = 0.0
        if n == 3:
            return mul(mul(x, x), x)
        if n < 0:
            rx = div(1.0, x)                             # inv(x) = one(x)/x
            if n == -2:
                return mul(rx, rx)
            if isfinite(x):
                xnlo = mul(neg(fma(x, rx, -1.0)), rx)
            x = rx
            n = -n
        while n > 1:
            if n & 1:
                err = self.muladd(y, xnlo, mul(x, ynlo), 'L')
                y, ynlo = self.two_mul(x, y)
                ynlo = add(ynlo, err)
            err = mul(mul(x, 2.0), xnlo)
            x, xnlo = self.two_mul(x, x)
            xnlo = add(xnlo, err)
            n >>= 1
        err = self.muladd(y, xnlo, mul(x, ynlo), 'E')
        a = self.muladd(x, y, err, 'F')                      # ifelse evaluates both arms
        b = mul(x, y)
        return a if (isfinite(x) and isfinite(err) and err != 0) else b

    def pow(self, x, n):                                 # pow.jl:58-70
        assert -2**12 <= n <= 3 * 2**13, "outside the power-by-squaring range"
        if n == 0:
            return 1.0
        if n == 1:
            return x
        if n == 2:
            return mul(x, x)
        return self.pow_body(x, n)


# ---- inputs ----------------------------------------------------------------------------------------

SPECIAL = [0.0, -0.0, math.inf, -math.inf, flt(0x7FF8000000000000), flt(0xFFF8000000000000),
           flt(0x7FF0000000000001), 5e-324, -5e-324, 2.2250738585072014e-308, 1.7976931348623157e308,
           1.0, -1.0, 2.0, 0.5, -2.0, 1.0000000000000002, 0.9999999999999999, 10.0, 0.1, 1.1, -1.1, 3.0]
SMALL_N = list(range(-40, 41)) + [-4096, -4095, 24576, 24575, 1024, -1024, 8192, -2048]


def gen(count, seed):
    r = random.Random(seed)
    for _ in range(count):
        u = r.random()
        n = r.choice(SMALL_N) if r.random() < 0.3 else r.randint(-4096, 24576)
        if u < 0.45:
            # |x^n| spread over binary64's range, so most results are finite and normal
            k = max(1, abs(n))
            x = math.exp(r.uniform(-745.0 / k, 709.0 / k))
            if r.random() < 0.3:
                x = -x
        elif u < 0.70:
            x = r.uniform(0.5, 2.0) * r.choice([1, -1])
        elif u < 0.95:
            x = flt(r.getrandbits(64))
        else:
            x = r.choice(SPECIAL)
        print(bits(x), n)


def check_chunk(args):
    lines, fused, sites = args
    ops = Ops(fused, sites)
    bad = []
    nan_payload = 0
    for line in lines:
        xb, n, rb = line.split()
        x, n, rb = flt(int(xb)), int(n), int(rb)
        mb = bits(ops.pow(x, n))
        if mb != rb:
            if isnan(flt(mb)) and isnan(flt(rb)):
                nan_payload += 1
            bad.append((xb, n, rb, mb))
    return len(lines), bad, nan_payload


def check(results, fused, jobs, sites="LEF"):
    lines = open(results).read().splitlines()
    k = max(1, len(lines) // (jobs * 8))
    chunks = [(lines[i:i + k], fused, sites) for i in range(0, len(lines), k)]
    total, bad, nanp = 0, [], 0
    with Pool(jobs) as p:
        for t, b, nn in p.imap_unordered(check_chunk, chunks):
            total += t; bad += b; nanp += nn
    label = ("have_fma, muladd fused at sites '%s'" % sites) if fused else "no FMA (-C x86-64)"
    print("model: %s; inputs: %d; mismatches: %d (of which both NaN, payload differs: %d)"
          % (label, total, len(bad), nanp))
    for xb, n, rb, mb in bad[:20]:
        print("  x=%r (0x%016x) n=%d julia=%r (0x%016x) model=%r (0x%016x)"
              % (flt(int(xb)), int(xb), n, flt(rb), rb, flt(mb), mb))


if __name__ == "__main__":
    if sys.argv[1] == "gen":
        gen(int(sys.argv[2]), int(sys.argv[3]))
    elif sys.argv[1] == "check":
        jobs = int(sys.argv[sys.argv.index("--jobs") + 1]) if "--jobs" in sys.argv else 4
        sites = sys.argv[sys.argv.index("--sites") + 1].replace("-", "") if "--sites" in sys.argv else "LEF"
        check(sys.argv[2], "--nofma" not in sys.argv, jobs, sites)
