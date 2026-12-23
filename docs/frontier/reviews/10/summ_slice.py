# Median and range of CPU (user + sys) per binary and program, from slice.sh output. Usage: summ_slice.py FILE
import sys,collections,statistics
d=collections.defaultdict(list); labs=[]; progs=[]
for l in open(sys.argv[1]):
    if l.startswith('#'): continue
    p=l.split()
    if len(p)<5: continue
    lab,prog=p[0],p[1]; cpu=float(p[2])+float(p[3])
    d[(lab,prog)].append(cpu)
    if lab not in labs: labs.append(lab)
    if prog not in progs: progs.append(prog)
print('%-14s'%'program'+''.join('%18s'%l for l in labs))
for pr in progs:
    row='%-14s'%pr
    for lab in labs:
        v=sorted(d[(lab,pr)])
        row+='%18s'%('%.2f (%.2f-%.2f)'%(statistics.median(v),v[0],v[-1]))
    print(row)
