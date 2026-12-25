# Gives each distinct choice to the first program that made it: split.py STATS-FOLDERS.. PROGRAMS OUT writes OUT/NAME.q and OUT/list
import sys,glob,os
*dirs,progs,out=sys.argv[1:]; seen={}; choices=sorted(set(l[6:].rstrip('\n') for d in dirs for f in glob.glob(d+'/*.stats') for l in open(f) if l.startswith('query ')))
num={c:i for i,c in enumerate(choices)}; lst=[]
for d in dirs:
    for f in sorted(glob.glob(d+'/*.stats')):
        b=os.path.basename(f)[:-len('.st.stats')]; p=f'{progs}/{os.path.basename(d)}/{b}.jl'; assert os.path.exists(p),p
        new=[c for c in (l[6:].rstrip('\n') for l in open(f) if l.startswith('query ')) if c not in seen and not seen.setdefault(c,b)==0]
        if new: lst.append(f'{os.path.basename(d)}-{b} {p}'); open(f'{out}/{os.path.basename(d)}-{b}.q','w').write(''.join(f'{num[c]}\t{c}\n' for c in new))
open(out+'/list','w').write('\n'.join(lst)+'\n'); print(len(choices),'choices',len(lst),'programs with new ones')
