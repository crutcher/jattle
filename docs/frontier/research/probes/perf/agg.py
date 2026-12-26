import sys,re,collections
txt=open(sys.argv[1]).read().split('received signal SIGINT')[1:]
self_=collections.Counter(); inc=collections.Counter(); n=0
for s in txt:
    parts=re.split(r'^Thread \d+ .*$',s,flags=re.M)
    s=next((p for p in parts[1:] if 'std::thread::finish' not in p),'')
    fr=re.findall(r'^#(\d+)\s+(?:0x[0-9a-f]+ in )?([^\s(]+(?:\s*<[^>]*>)?)',s,re.M)
    if not fr: continue
    n+=1; self_[fr[0][1]]+=1
    for f in {x[1] for x in fr}: inc[f]+=1
print('samples',n)
print('SELF'); [print(f'{v*100/n:5.1f}% {k[:150]}') for k,v in self_.most_common(18)]
print('INCLUSIVE'); [print(f'{v*100/n:5.1f}% {k[:150]}') for k,v in inc.most_common(30)]
