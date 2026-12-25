# Compares Verne's answers (*.a) with rc1's (*.x): tally.py FOLDER
import sys,glob,collections,re
C=collections.Counter
def load(folder):
    for x in sorted(glob.glob(folder+'/*.x')):
        ms=[];qs={};lost=[]
        for l in open(x):
            if l[0]=='M': p=l.rstrip('\n').split('\t'); h=p[0].split(' '); ms.append((h[1],h[2] if h[1]=='X' else '',set(filter(None,p[1].split(';'))),p[2],p[3]))
            elif l[0]=='Q': p=l.rstrip('\n').split('\t'); h=p[0].split(' '); qs[h[1]]=(h[2],h[3],int(h[4]),int(h[5]),int(h[6]),[(int(a),int(b),c) for a,b,c in (z.split(':') for z in p[1].split())],p[2],p[3])
            elif l[0]=='L': p=l.rstrip('\n').split('\t'); lost.append((p[0].split(' ',2)[2],p[1]))
        an={l.split()[0]:l.split()[1:] if len(l.split())==8 else None for l in open(x[:-2]+'.a')}
        yield x.split('/')[-1][:-2],ms,qs,an,lost
def main(folder,skip=()):
    pair=C();bad=[];out=C();env=C();envbad=[];n=0
    for name,ms,qs,an,lost in load(folder):
        if name in skip: continue
        for l in lost: out['call type not representable: '+l[0]]+=1; n+=1
        for q,(ck,cw,w,nap,strict,cs,sp,text) in qs.items():
            n+=1; a=an.get(q)
            if a is None: a=['','-','.','-','0','0','-']     # no candidates
            said,whole,order,best,unk,left,e=a
            assert len(said)==len(cs),(name,q)
            for c,(m,ap,why) in zip(said,cs):
                pair[c,ap]+=1
                if (c in 'Nnf' and ap) or (c in 'Yyo' and not ap): bad.append((c,ap,text.split(' => ')[0],ms[m][3]))
            if ck=='X': out['call type not representable: '+cw]+=1; continue
            right='-' if w<0 else str(w)
            if whole!='-': out['A whole table closed, dispatch::dispatch: '+('right' if whole==('none' if w<0 else 'r%d'%w) else 'right (ambiguous)' if whole=='amb' and w<0 else 'WRONG '+whole+' '+text)]+=1
            unkn=sum(c in 'gfx' for c in said); gx=sum(c in 'gx' for c in said)
            if best=='-':
                shown=any(c in 'Yyo' for c in said)
                k='no candidate shown' if not shown else 'several shown, none beats the rest'
                v='undecided: '+k if unkn else 'decided none'
                if not unkn and w<0: v='right: no method'
                elif not unkn and not shown: v='WRONG: none, rc1 runs one: '+text
            else:
                v=('right' if best==right else 'other winner')+(': every rival decided' if unkn==0 else ': beats the undecided too' if left=='0' else ', but rivals undecided')
            out['B '+v]+=1
            if best!='-' and best==right and e!='-':
                got=[bytes.fromhex(z).decode() for z in e.split('|') if z]; want=[bytes.fromhex(z).decode() for z in sp.split('|') if z]
                env[got==want]+=1
                if got!=want: envbad.append((text,got,want))
    print(n,'choices'); 
    for k,v in sorted(out.items()): print(f'{v:6} {k}')
    print('pairs'); [print(f'{v:8} said {k[0]} rc1 {k[1]}') for k,v in sorted(pair.items())]
    print('wrong pairs',len(bad)); [print('  ',v,*b) for b,v in C(bad).most_common(40)]
    print('static parameters',dict(env)); [print('  ',*z) for z in envbad[:15]]
if __name__=='__main__': main(sys.argv[1],sys.argv[2:])
