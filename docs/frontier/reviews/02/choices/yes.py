# The tests that rc1 answers yes on a signature with variables, by what the signature has; and the order questions: yes.py FOLDER
import sys,collections
sys.path.insert(0,__file__.rsplit('/',1)[0]); from tally import load
C=collections.Counter; y=C(); f=C(); o=C(); no=C(); ex={}; rows=C()
for name,ms,qs,an,lost in load(sys.argv[1]):
    for q,(ck,cw,w,nap,strict,cs,sp,text) in qs.items():
        a=an.get(q) or ['','-','.']
        rows[len(cs)]+=1
        if ck!='X':
            for c,(m,ap,why) in zip(a[0],cs):
                if ms[m][0]=='G' and ap: k=(';'.join(sorted(ms[m][2]))+{'V':' + value','U':' + undetermined'}.get(why,'')) or 'plain'; y[k,c]+=1; ex.setdefault((k,c),text.split(' => ')[0]+'   <:   '+ms[m][3])
                if ms[m][0]=='G' and not ap: no[why,c]+=1
        for d,m in zip(a[2][:-1],[m for m,ap,_ in cs if ap and m!=w]): o[('closed' if ms[m][0]=='A' and ms[w][0]=='A' else 'open' if 'X' not in (ms[m][0],ms[w][0]) else 'not held'),'strict' if strict else 'needs rules',d]+=1
for (k,c),n in sorted(y.items(),key=lambda z:-z[1]): print(f'{n:6} {c} {k:60} {ex[k,c][:170]}')
print('no',sorted(no.items())); print('order',sorted(o.items()))
t=sorted(rows.elements()); print('candidates per choice: median',t[len(t)//2],'max',t[-1],'mean',sum(t)/len(t))
