# table.py: reads lines "name n k j1 e1 j2 e2" (one a round) and prints the medians, the twins' spread and Julia's time over the engine's.
import sys, statistics as st
d = {}
for l in sys.stdin:
    w = l.split()
    if len(w) != 7: print("#", l.strip()); continue
    d.setdefault((w[0], int(w[1])), []).append([float(x) for x in w[3:]])
cut = lambda x: int(x * 100) / 100       # cut off, not rounded: 1.05 means at least 1.05
print(f"{'name':20}{'n':>7}{'julia ns':>12}{'engine ns':>12}{'ratio':>8}{'low':>7}{'high':>7}{'twins':>8}")
for (n, s), rows in d.items():
    j = st.median([(r[0] + r[2]) / 2 for r in rows]); e = st.median([(r[1] + r[3]) / 2 for r in rows])
    q = sorted((r[0] + r[2]) / (r[1] + r[3]) for r in rows)
    t = max(abs(st.median([r[0] / r[2] for r in rows]) - 1), abs(st.median([r[1] / r[3] for r in rows]) - 1))
    print(f"{n:20}{s:7}{j:12.0f}{e:12.0f}{cut(st.median(q)):8.2f}{cut(q[0]):7.2f}{cut(q[-1]):7.2f}{100*t:7.1f}%")
