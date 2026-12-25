# What each choice still needs, and what each missing piece would unlock, alone and in the best order: gaps.py FOLDER [skip..]
import sys,collections
sys.path.insert(0,__file__.rsplit('/',1)[0]); from tally import load
C=collections.Counter
NO='N1 a "no", by cheap tests: length, a closed element, a type name, a bound'
NOF='N2 a "no" that only the full search finds'
REP={'type_value_that_is_a_UnionAll':'R1 the lookup type of a type with a `where` (Core.TypeEgal of Vector)','AddrSpace':'R2 a parameter that is an address space (Memory, MemoryRef)',
 'tuple_of_symbols':'R3 a parameter that is a tuple of symbols, or a function (NamedTuple)','typeof(names)':'R3 a parameter that is a tuple of symbols, or a function (NamedTuple)',
 'Vararg':'R4 Vararg{T,N} with a variable N','free type variable':'R5 the lookup type of a type with a free variable'}
FE={'Type{T} with a variable':'Y1 yes through Type{T} with a variable (and `Type`)','Type (any type value)':'Y1 yes through Type{T} with a variable (and `Type`)','inner where':'Y2 yes through a `where` inside the signature (Vector, AbstractArray)',
 "inner where, under a type's parameter":"Y5 yes through a `where` or union under a type's parameter","union with a variable, under a type's parameter":"Y5 yes through a `where` or union under a type's parameter",
 'bound names a variable':'Y6 yes with a bound that names a variable','where in a bound':'Y6 yes with a bound that names a variable','lower bound':'Y7 lower bound'}
V='Y3 yes with a variable that stands for a value (AbstractArray, Array, Val{3})'
U='Y4 yes with a variable that nothing determines'
O1='O1 order: one signature under another, with variables'; O2='O2 order: the specificity rules, with variables'
def reps(s): return {v for k,v in REP.items() if k in s}
LAZY=False; STD=True
def needs(folder,skip=()):
    for name,ms,qs,an,lost in load(folder):
        if name in skip: continue
        for why,t in lost: yield t,{'R5 the lookup type of a type with a free variable'},name
        for q,(ck,cw,w,nap,strict,cs,sp,text) in qs.items():
            a=an.get(q) or ['','-','.']; n=set(reps(cw)) if ck=='X' else set(); said=a[0]
            for c,(m,ap,why) in zip(said,cs):
                kind,rw,fe,_,_=ms[m]
                if kind=='A' and ck!='X': assert c in 'YN'; continue
                if kind=='A': continue
                if not STD and ap==0 and ms[m][4].split('.')[0] not in ('Base','Core','Main'): continue
                if kind=='X' and LAZY and not ap and why!='d': n.add(NO); continue
                if kind=='X': n|=reps(rw)
                if ap:
                    if c in 'yo': continue
                    f={FE[x] for x in fe}|({V} if why=='V' else {U} if why=='U' else set())
                    n|=f or ({'Y8 yes, other'} if ck!='X' else set())
                else: n.add(NOF if why=='d' else NO)
            order=a[2][:-1]
            other=[m for m,ap,_ in cs if ap and m!=w]
            if w>=0:
                for d,m in zip(order,other):
                    if ms[m][0]=='A' and ms[w][0]=='A': assert d=='1',(text,ms[m]); continue
                    if d!='1': n.add(O1 if strict else O2)
            yield text,n,name
def main(folder,skip):
    L=list(needs(folder,skip)); tot=len(L); print(tot,'choices; need nothing:',sum(not n for _,n,_ in L))
    al=C(k for _,n,_ in L for k in n); only=C(next(iter(n)) for _,n,_ in L if len(n)==1)
    print('\npiece | choices that need it | unlocked by it alone')
    for k,v in al.most_common(): print(f'{k} | {v} | {only[k]}')
    # best order: greedy, but looking two and three pieces ahead when one alone gives little
    import itertools
    have=set(); left=set(al); done=sum(not n for _,n,_ in L); print('\nbest order (adds, total, share)')
    groups=C(frozenset(n) for _,n,_ in L)
    cnt=lambda h: sum(v for n,v in groups.items() if n<=h)
    while left:
        best=max((( (cnt(have|set(c))-done)/len(c),-len(c),tuple(sorted(c))) for r in (1,2,3) for c in itertools.combinations(sorted(left),r)))
        c=best[2]; have|=set(c); left-=set(c); now=cnt(have); print(f'  +{now-done:5} {now:5} {100*now/tot:5.1f}%  '+' AND '.join(c)); done=now
if __name__=='__main__':
    LAZY='lazy' in sys.argv; STD='nostd' not in sys.argv
    main(sys.argv[1],[x for x in sys.argv[2:] if x not in ('lazy','nostd')])
