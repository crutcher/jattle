# summary.py: makes results/TABLE.md from the checks, the times, the shares and the forecast. Reasons are written by hand below.
import re
WHY = {
 "PNorm": "`x^3.0` is a costly call; its polynomial runs on columns", "SearchSorted": "Julia mispredicts the halving's branch; lanes don't branch",
 "ChiSquareTest": "series with an exit, divisions and `log`", "BlackScholes": "`log` and `exp` on columns; most of the gain is eaten by loads and stores between instructions",
 "CoprimePairs": "Euclid's divisions overlap across lanes; at 4,096 a block has only 45 lanes", "RealizedVolatility": "`log` on columns, then two sums in order",
 "ResistorTolerance": "eight divisions a turn overlap in Julia's loop too", "CalendarDays": "divisions by constants, which Julia turns into multiplications",
 "GameOfLife": "nine loads a cell by index", "BilinearSample": "four loads by index", "NBodyGravity": "Julia's out-of-order core overlaps the divisions by itself",
 "SobelFilter": "eight loads a pixel, short rows", "PrimeSieve": "one store a turn", "BesselTable": "the recursion runs in frames, but `sin` and `cos` have many branches",
 "TridiagonalLDLt": "each turn needs the last", "SorSweep": "each turn needs the last", "InsertionSort": "about 30 shifts a turn, each needs the last", "WelfordVar": "each turn needs the last",
 "LorenzRK4": "each turn needs the last", "MovingAverageGaps": "each turn needs the last", "GenericLU": "rows of 1 to 23 elements", "Histogram": "counts are stored one by one",
 "Sha1Blocks": "each turn needs the last", "Levenshtein": "each cell needs its left neighbour", "Correlation": "refused: a sum of floats under `@simd`, whose order Julia leaves open",
 "FindTrueBits": "each turn needs the last", "CollatzMemo": "a table that later turns read: blocks of one lane",
 "QuickSort": "refused while running: its recursion stores, so its calls may not share a frame", "LogisticSGD": "refused: exchanges and allocates arrays between turns", "ParseIntegers": "refused: `push!`, strings, and an error text made in the loop",
 "Mandelbrot": "each step waits for the last, so Julia can't overlap; lanes do. At 4,096 a row has only 64 lanes", "KMeansAssign": "15 squared differences a point", "RecursiveFFT": "no test: only the outermost call's loop ran in the engine",
 "FisherZ": "`atanh` in `Float32` branches", "TrackLength": "`sin`, `cos`, `asin` with many branches", "KeplerNewton": "`sin` and `cos` with many branches", "InvPerm": "stores by index that later turns read",
 "IsingMetropolis": "the random generator's state goes from turn to turn", "SparseMatVec": "columns of 0 to 10 entries", "MatMul": "Julia's inner loop is vectorized; rows of 16",
 "XoshiroFill": "refused: a mutable struct for the state", "Utf8Length": "refused: an error inside the translator" }
def times(f):
    d = {}
    for l in open(f):
        w = l.split()
        if len(w) == 8 and w[1].isdigit(): d.setdefault(w[0], {})[int(w[1])] = (float(w[4]), float(w[7][:-1]))
    return d
def checks(f): return {l.split()[0]: l[20:31].strip() for l in open(f) if re.match(r"\w+ ", l)}
share = {l.split()[0]: l[20:].strip() for l in open("results/share.txt")}
fore = {}
for l in open("set/FORECAST.md"):
    m = re.match(r"\| (\w+) \| (.*?) \| (.*?) \|", l)
    if m: fore[m[1]] = (m[2], m[3])
def ratio(t, n): return "–" if n not in t else (f"**{t[n][0]:.2f}**" if t[n][0] >= 1.05 else f"{t[n][0]:.2f}") + ("*" if t[n][1] > 3 else "")
out = ["# The 42 loops: bits, and Julia's time over the engine's", "",
 "One core of the M2 Max, five rounds, medians, Julia as written. Above 1 the engine is faster; bold from 1.05. A star: the two twins are more than 3% apart.",
 "**Columns:** share of the estimated cost that is work on columns, for each loop nest; the rest goes lane by lane. *In order* means no block at all. Made by `mac/summary.py` from `check*.txt`, `time*.txt` and `share.txt`.", ""]
for title, c, t, names in (("The 30", "results/check.txt", "results/time.txt", "set/set.jl"), ("The 12 that were sealed until the translator was frozen", "results/check.sealed.txt", "results/time.sealed.txt", "set/sealed.jl")):
    C, T = checks(c), times(t); N = [m[1] for m in re.finditer(r"^module (\w+)", open(names).read(), re.M) if m[1] not in ("LoopSet", "LoopSealed", "Inputs")]
    N.sort(key=lambda n: -T.get(n, {}).get(65536, (-1, 0))[0]); same = [n for n in N if C[n] == "same bits"]
    out += [f"## {title}", "", f"Same bits: {len(same)} of {len(N)}. At least 1.05: {sum(T.get(n, {}).get(4096, (0, 0))[0] >= 1.05 for n in same)} at n = 4,096, {sum(T.get(n, {}).get(65536, (0, 0))[0] >= 1.05 for n in same)} at n = 65,536.", "",
        "| Loop | Bits | n = 4,096 | n = 65,536 | " + ("Forecast | " if title == "The 30" else "") + "Columns | Why |", "|---|---|---|---|" + ("---|" if title == "The 30" else "") + "---|---|"]
    for n in N:
        s = C[n]; s = "same" if s == "same bits" else "gives up" if s.startswith("GIVES") else "no"; tt = T.get(n, {}) if s == "same" else {}
        out.append(f"| {n} | {s} | {ratio(tt, 4096)} | {ratio(tt, 65536)} | " + (f"{fore[n][1]} | " if title == "The 30" else "") + f"{(share.get(n, '–') if s == 'same' else '–')} | {WHY[n]} |")
    out.append("")
open("results/TABLE.md", "w").write("\n".join(out)); print("\n".join(l for l in out if l.startswith("Same") or "**" in l))
