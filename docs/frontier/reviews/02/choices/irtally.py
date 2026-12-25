# What `ir` can hold of the methods the runs chose: irtally.py FOLDER METHODS.TXT
import sys,glob,collections,itertools
C=collections.Counter; M={}
for f in sorted(glob.glob(sys.argv[1]+'/*.ir')):
    for l in open(f):
        if l[0]=='K':
            k,sig,gen,n,miss=l[2:].rstrip('\n').split('\t'); M.setdefault((k,sig),(gen,int(n),[set(x.split(':',1)[1].split('+')) for x in miss.split('|') if x]))
want=set(l.strip() for l in open(sys.argv[2])); have=set(k for k,_ in M)
print(len(M),'methods by signature,',len(have),'by place; recorded',len(want),'missing here',len(want-have),sorted(want-have)[:12],'extra',len(have-want),sorted(have-want)[:5])
gen=[k for k,v in M.items() if v[0]]; print('generated',len(gen))
st=sum(v[1] for v in M.values()); bad=sum(len(v[2]) for v in M.values()); print('statements',st,'can hold',st-bad,f'{100*(st-bad)/st:.1f}%'); whole=sum(not v[2] for v in M.values()); print('methods held whole',whole,f'{100*whole/len(M):.1f}%')
N={k:set().union(*v[2]) for k,v in M.items()}
stm=C(p for v in M.values() for s in v[2] for p in s); al=C(p for n in N.values() for p in n); only=C(next(iter(n)) for n in N.values() if len(n)==1)
print('\npiece | statements | methods blocked | methods it alone unlocks')
for k,v in al.most_common(): print(f'{k} | {stm[k]} | {v} | {only[k]}')
groups=C(frozenset(n) for n in N.values()); cnt=lambda h:sum(v for n,v in groups.items() if n<=h)
have=set(); left=set(al); done=cnt(have); print('\nbest order')
while left:
    c=max(((cnt(have|set(c))-done)/len(c),-len(c),tuple(sorted(c))) for r in(1,2) for c in itertools.combinations(sorted(left),r))[2]
    have|=set(c); left-=set(c); now=cnt(have); print(f'  +{now-done:4} {now:5} {100*now/len(M):5.1f}%  '+' AND '.join(c)); done=now
