# How the count changes with what a give-up is taken to mean: readings.py FOLDER [skip..]
import sys,collections
sys.path.insert(0,__file__.rsplit('/',1)[0]); from tally import load
C=collections.Counter
def main(folder,skip):
    R={k:C() for k in ('strict','fragment theorem','every give-up a no')}; wrong=[]; progs=collections.defaultdict(list)
    for name,ms,qs,an,lost in load(folder):
        if name in skip: continue
        for k in R: R[k]['not representable']+=len(lost)
        for q,(ck,cw,w,nap,strict,cs,sp,text) in qs.items():
            if ck=='X':
                for k in R: R[k]['not representable']+=1
                continue
            a=an.get(q) or ['','-','.','-','0','0','-']; said=a[0]; best=a[3]; right='-' if w<0 else str(w)
            for k,und in (('strict','gfx'),('fragment theorem','gx'),('every give-up a no','')):
                if any(c in und for c in said): R[k]['gave up']+=1; continue
                if best=='-' and w>=0 and any(c in 'Yyo' for c in said): R[k]['gave up on the order']+=1; continue
                if best==right: R[k]['right']+=1
                else:
                    R[k]['wrong']+=1
                    if k!='strict':
                        wm=[(c,ms[m][2],why) for c,(m,ap,why) in zip(said,cs) if m==w]
                        wrong.append((k,text,'no method' if best=='-' and not any(c in 'Yyo' for c in said) else 'ambiguous' if best=='-' else ms[int(best)][3],wm))
    n=sum(R['strict'].values()); print(n,'choices')
    for k,c in R.items(): print(f'{k:20}',{a:f'{b} ({100*b/n:.1f}%)' for a,b in c.items()})
    print('wrong under the fragment theorem:'); [print('  ',t,'| Verne:',v,'|',m) for k,t,v,m in wrong if k=='fragment theorem']
    g=[x for x in wrong if x[0]=='every give-up a no']; print('wrong if every give-up is a no:',len(g),C(x[2] if x[2] in('no method','ambiguous') else 'another method' for x in g))
    print(C(';'.join(sorted(x[3][0][1]))+(' V' if x[3][0][2]=='V' else '') if x[3] else '' for x in g).most_common(12))
if __name__=='__main__': main(sys.argv[1],sys.argv[2:])
