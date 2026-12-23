# Medians per binary, K and N from sweep.sh output, and per-call cost (time(K, Nmax) - time(K, 0)) / Nmax.
import sys,collections,statistics
d=collections.defaultdict(list)
for l in open(sys.argv[1]):
    if l.startswith('#'): continue
    p=l.split()
    d[(p[0],int(p[1]),int(p[2]))].append(float(p[3])+float(p[4]))
labs=[]; [labs.append(k[0]) for k in d if k[0] not in labs]
Ks=sorted({k[1] for k in d})
print('median CPU s (range) and per-call cost')
for lab in labs:
    Ns=sorted({k[2] for k in d if k[0]==lab})
    print(lab)
    for K in Ks:
        row='  K=%5d'%K
        med={}
        for N in Ns:
            v=sorted(d[(lab,K,N)]); med[N]=statistics.median(v)
            row+='  N=%-5d %.3f (%.3f-%.3f)'%(N,med[N],v[0],v[-1])
        N2=max(Ns)
        row+='   per call %.1f us'%((med[N2]-med[0])/N2*1e6)
        print(row)
