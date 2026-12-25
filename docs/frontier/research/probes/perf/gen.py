def w(n,s): open(n,'w').write(s)
for K in (100,400,1600,6400):
    # K functions, last one called in a loop
    w(f'defs_{K}.jl', ''.join(f'h{i}(x) = x\n' for i in range(K))+'println(1)\n')
    w(f'globs_{K}.jl', ''.join(f'g{i} = {i}\n' for i in range(K))+f'function f(n)\n s=0\n i=0\n while i<n\n  i+=1\n  s+=g{K-1}\n end\n s\nend\nprintln(f(10000))\n')
for K in (1,9,27):
    ts=['Int','Float64','Bool']
    sigs=[(a,b,c) for a in ts for b in ts for c in ts][:K]
    w(f'meth_{K}.jl', ''.join(f'm(a::{a},b::{b},c::{c}) = 1\n' for a,b,c in sigs)+'function f(n)\n s=0\n i=0\n while i<n\n  i+=1\n  s+=m(1,1,1)\n end\n s\nend\nprintln(f(10000))\n')
for N in (100,200,400,800):
    w(f'deep_{N}.jl', f'h(x) = 1\nfunction f(n)\n t = (1,)\n s=0\n i=0\n while i<n\n  i+=1\n  t = (t,)\n  s+=h(t)\n end\n s\nend\nprintln(f({N}))\n')
for N in (100,200,400,800):
    w(f'copy_{N}.jl', f'function f(n)\n t = ({",".join(["1"]*N)},)\n s=0\n i=0\n while i<10000\n  i+=1\n  u = t\n  s+=1\n end\n s\nend\nprintln(f(0))\n')
for N in (25000,50000,99000,200000):
    w(f'rec_{N}.jl', f'f(n) = n == 0 ? 0 : 1 + f(n-1)\nprintln(f({N}))\n')
w('top.jl','s = 0\nfor i in 1:200000\n global s\n s += i\nend\nprintln(s)\n')
w('stream.jl','function spin()\n i=0\n while true\n  i+=1\n end\nend\nprintln(1)\nspin()\n')
