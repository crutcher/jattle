import sys, collections, statistics
d = collections.defaultdict(list)
for fn in sys.argv[1:]:
    for line in open(fn):
        if line.startswith('#') or not line.strip(): continue
        p = line.split()
        if len(p) < 8: continue
        label, prog, run, wall, user, sys_, rss, rc = p[:8]
        if rc != '0': continue
        d[(label, prog)].append((float(wall), float(user)))
for (label, prog), xs in sorted(d.items()):
    w = [x[0] for x in xs]; u = [x[1] for x in xs]
    print(f"{label:14s} {prog:22s} n={len(xs)} wall median {statistics.median(w):6.2f} [{min(w):.2f}-{max(w):.2f}]  user median {statistics.median(u):6.2f} [{min(u):.2f}-{max(u):.2f}]")
