"""Writes the review's program-size probes (RFC 10) beside this file. Run: python3 gen.py

fc_K.jl:    K one-method functions k0..k(K-1), then 2,000 calls of another one-method function.
fca_K.jl:   the same, with the K functions defined after the called one (same cost: order doesn't matter).
fns_2000.jl / abs_2000.jl / vals_2000.jl / none_0.jl: 2,000 functions, abstract types or globals (or none),
            then the types probe's 20,000-call loop (research/probes/perf/types_*.jl).
globs_0.jl, globs_6400.jl: the globals probe (research/probes/perf/gen.py) at 0 and 6,400 globals.
nested_1000.jl, types_2000x3.jl, fc_1000x2.jl: longer variants, for the gdb sampler.
sw_K_N.jl:  the many-functions sweep (follow-up): K one-method functions, then N calls of one defined after
            them, K in 0, 125, 250, 500, 1000, 2000 and N in 0, 4000, 40000. Per-call cost is
            (time(K, N) - time(K, 0)) / N.
"""
import os
here = os.path.dirname(os.path.abspath(__file__))
def w(name, text):
    open(os.path.join(here, name), 'w').write(text)
calls = 'h(x) = 1\nfunction f(n)\n s=0\n i=0\n while i<n\n  i+=1\n  s+=h(i)\n end\n s\nend\n'
for K in (0, 125, 250, 500, 1000):
    defs = ''.join(f'k{i}(x) = x\n' for i in range(K))
    w(f'fc_{K}.jl', defs + calls + 'println(f(2000))\n')
    w(f'fca_{K}.jl', calls.replace('h(x) = 1\n', 'h(x) = 1\n' + defs) + 'println(f(2000))\n')
w('fc_1000x2.jl', ''.join(f'k{i}(x) = x\n' for i in range(1000)) + calls + 'println(f(2000))\nprintln(f(2000))\n')
w('fns_2000.jl', ''.join(f'k{i}(x) = x\n' for i in range(2000)) + calls + 'println(f(20000))\n')
w('abs_2000.jl', ''.join(f'abstract type A{i} end\n' for i in range(2000)) + calls + 'println(f(20000))\n')
w('vals_2000.jl', ''.join(f'v{i} = {i}\n' for i in range(2000)) + calls + 'println(f(20000))\n')
w('none_0.jl', calls + 'println(f(20000))\n')
w('types_2000x3.jl', ''.join(f'struct S{i} end\n' for i in range(2000)) + calls + 'println(f(20000))\n' * 3)
loop = 'function f(n)\n s=0\n i=0\n while i<n\n  i+=1\n  s+=@G@\n end\n s\nend\nprintln(f(10000))\n'
w('globs_0.jl', loop.replace('@G@', '1'))
w('globs_6400.jl', ''.join(f'g{i} = {i}\n' for i in range(6400)) + loop.replace('@G@', 'g6399'))
nested = open(os.path.join(here, '../../../research/probes/perf/nested.jl')).read()
w('nested_1000.jl', nested.replace('@N@', '1000'))
for K in (0, 125, 250, 500, 1000, 2000):
    defs = ''.join(f'k{i}(x) = x\n' for i in range(K))
    for N in (0, 4000, 40000):
        w(f'sw_{K}_{N}.jl', defs + calls + f'println(f({N}))\n')
