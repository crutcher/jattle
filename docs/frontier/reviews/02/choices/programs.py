# How many whole programs have every choice answered: programs.py FOLDER STATS-FOLDERS..
import sys,glob,collections
sys.path.insert(0,__file__.rsplit('/',1)[0]); import gaps
gaps.LAZY=True; N={t:n for t,n,_ in gaps.needs(sys.argv[1])}
P=[[N[l[6:].rstrip('\n')] for l in open(f) if l.startswith('query ')] for d in sys.argv[2:] for f in sorted(glob.glob(d+'/*.stats'))]
print(len(P),'programs; choices each: median',sorted(map(len,P))[len(P)//2]); have=set()
order=['',gaps.NO,gaps.NOF,'R1','Y1','O1','Y2','R2','Y3','R5','Y5','R4','R3','Y4','O2','Y6','Y7']
for o in order:
    have|={k for n in N.values() for k in n if o and k.startswith(o)}; print(f"{o[:40]:42} whole programs {sum(all(n<=have for n in p) for p in P):4}   median share of a program's choices {sorted(sum(n<=have for n in p)/len(p) for p in P if p)[len(P)//2]:.2f}")
