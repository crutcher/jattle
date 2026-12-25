# Writes antt/src/MemEdges.antt: closed runs of reverse! and searchsortedfirst over a heap, with the answers that Python's reversal and bisect_left give
W="add ashr band below_zero bor bxor cut differ digits flip flipsign lshr mag mul mul_leaves neg ones quot quot_leaves rem same_word shl sle slt sub ult up widen word low_zeros"
o='''from Prim.Native.Nat use ℕ
from std.List use [], ◌∷◌
from std.Path use refl, ◌≡◌
from base.Heap use Heap, hsteps
from base.Kernel use State, done, int, own, start
from base.MemImage use image, reverse_fn, searchsortedfirst_fn
from base.MemStatements use vector, words
from base.Words use %s
abbrev heap : ℕ → _ → Heap
'''%W.replace(" ",", ")
o=o.replace("abbrev heap : ℕ → _ → Heap\n","")
def h(xs): 
    l="[ "+", ".join(map(str,xs))+" ]" if xs else "[]"
    return "[ vector 7 2 %d, record { type = 8; cells = words %s } ]"%(len(xs),l)
for n in range(0,8):
    xs=[(5*i+3)%17 for i in range(n)]
    o+="r%d : hsteps image 1800 (%s, start image [ reverse_fn, own 20 1 ]) ≡ (%s, done (own 20 1))\nunfolding %s\nr%d = refl\n"%(n,h(xs),h(xs[::-1]),W,n)
c=0
import bisect
for n in range(0,7):
    xs=sorted((5*i+3)%11 for i in range(n))
    for x in range(-1,12,2):
        w=x%2**64; c+=1
        o+="s%d : hsteps image 900 (%s, start image [ searchsortedfirst_fn, own 20 1, int 0 %d ]) ≡ (%s, done (int 0 %d))\nunfolding %s\ns%d = refl\n"%(c,h(xs),w,h(xs),bisect.bisect_left(xs,x)+1,W,c)
open(__import__('os').path.dirname(__import__('os').path.abspath(__file__))+'/../antt/src/MemEdges.antt','w').write(o); print(c+8)
