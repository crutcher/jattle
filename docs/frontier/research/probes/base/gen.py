# Regenerates the larger base-stream probe programs (d*, m*, n*), which were
# left out of the branch for size. Usage: python3 gen.py [outdir]
import itertools, os, sys
out = sys.argv[1] if len(sys.argv) > 1 else '.'
T8 = ['Int64', 'Float64', 'Bool', 'Nothing', 'Tuple{Int64,Int64}',
      'Tuple{Bool}', 'Tuple{Float64}', 'Tuple{}']
T10 = T8 + ['Any', 'Union{Int64,Bool}']
def w(name, s):
    with open(os.path.join(out, name), 'w') as f: f.write(s)
def methods(types, k):
    sigs = itertools.islice(itertools.product(types, repeat=4), k)
    return ''.join('g(%s) = 1\n' % ', '.join('a%d::%s' % (i, t) for i, t in enumerate(s))
                   for s in sigs)
for n in (500, 2000, 4000, 8000, 16000):   # d: n one-method functions
    w('d%d.jl' % n, ''.join('f%d(x::Int64) = x + %d\n' % (i, i) for i in range(n)) + 'println(f0(1))\n')
for k in (200, 800):                        # m: k methods of one function, one call
    w('m%d.jl' % k, methods(T8, k) + 'println(g(1,1,1,1))\n')
for k in (1000, 4000, 8000):                # n: k methods incl. Any and Union, 100 calls
    w('n%d.jl' % k, methods(T10, k) + 'println(g(1,1,1,1))\n' * 100)
