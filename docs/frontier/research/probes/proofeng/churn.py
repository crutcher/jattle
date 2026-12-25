import subprocess,re,collections
out=subprocess.run(['git','log','-M','--numstat','--format=@@%h|%ad|%s','--date=short'],capture_output=True,text=True).stdout
commits=[]
for blk in out.split('@@')[1:]:
    ls=blk.split('\n'); h,d,s=ls[0].split('|',2)
    fs=[l.split('\t') for l in ls[1:] if '\t' in l]
    commits.append((h,d,s,fs))
def cls(p):
    if not p.endswith(('.rt','.antt')):return None
    s=p.split('/')
    for k in('specs','proofs','lemmas','src'):
        if k in s: return {'src':'code','specs':'specs','proofs':'proofs','lemmas':'proofs'}[k]
def crate(p):
    s=p.split('/'); return s[2] if len(s)>2 and s[1] in('verne','math','rattle') else s[1]
def stat(c):
    t=collections.Counter(); cr=collections.Counter(); n=0
    for a,d,p in c[3]:
        k=cls(p)
        if not k or a=='-':continue
        n+=1; t[k]+=int(a)+int(d); t[k+'-del']+=int(d); cr[crate(p)]+=int(a)+int(d)
    return n,t,cr
import sys
pat=sys.argv[1]
for c in commits:
    if re.search(pat,c[2]):
        n,t,cr=stat(c)
        print(c[0],c[1],c[2][:70],'| files',n,'code',t['code'],'specs',t['specs'],'proofs',t['proofs'],'del(p)',t['proofs-del'],dict(cr))
