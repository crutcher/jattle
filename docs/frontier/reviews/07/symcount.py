import re,sys,os
root=sys.argv[1]
os.chdir(root)
def strip(l,rt):
    return l.split('//')[0] if rt else l.split('--')[0]
files=[]
for d,_,fs in os.walk('.'):
    for f in fs:
        if f.endswith(('.antt','.rt')): files.append(os.path.join(d,f)[2:])
tot={}
for p in sorted(files):
    rt=p.endswith('.rt')
    src=open(p,encoding='utf-8').read().split('\n')
    antt_bare=False
    for l in src:
        if re.search(r'from Rattle\.ast\.specs use (.*,\s*)?sym(\s*,|\s*$)',l): antt_bare=True
    if p=='ast/specs/Lib.antt': antt_bare=True
    hits=[]; com=0
    for i,l in enumerate(src,1):
        c=strip(l,rt)
        if rt:
            pat=r'(Expr::Sym\b)'
            if p=='ast/src/lib.rt': pat=r'(Expr::Sym\b|^\s*Sym\(|ghost Sym\b|=\s*\{\s*specs\.sym\s*\})'
        else:
            pat=r'(\be_sym\b|(?<![\w.-])a\.sym\b|(?<![\w.-])spec\.sym\b|(?<![\w.-])specs\.sym\b)'
            if antt_bare: pat=r'(\be_sym\b|(?<![\w.-])a\.sym\b|(?<![\w.-])spec\.sym\b|(?<![\w.-])sym(?![\w\'-]))'
        if re.match(r'\s*(from|use|open)\b',c): continue
        n=len(re.findall(pat,c))
        if n: hits.append((i,n,l.strip()))
        allw=len(re.findall(r'\b(e_sym|a\.sym|Sym)\b',l))-len(re.findall(r'\b(e_sym|a\.sym|Sym)\b',c))
        com+=allw
    if hits:
        print('FILE',p,'lines',len(hits),'occurrences',sum(h[1] for h in hits),'comment-mentions',com)
        for h in hits: print('   ',h[0],h[1],h[2][:150])
