# writes src/PowermodSteps.antt: the paths that paths.py found, cut at two more places and with a variable for each word
import re
O=[]; o=O.append
BIG={'to_seek','quick_on','many','quick_even','quick_odd','quick_end_0','quick_end_plus','quick_end_minus'}|{f'{a}_{b}_{c}' for a in ('up','down') for b in ('up','down') for c in ('same','more','rest')}
o('''-- Written by steps.py from what paths.py found: the paths of `powermod` for p ≥ 0, cut also where |m| and the base are known, one lemma each
from Prim.Native.Nat use bit_and, ℕ, ◌%◌, ◌-◌, ◌/◌
from native.Bool use eqb
from std.Bool use Bool, cond, false, not, true
from std.List use [], ◌∷◌
from std.Option use none, some
from base.Image use powermod_fn
from base.Kernel use State, blank, bool, done, empty, int, more, obj, raised, run, ty
from base.Fast use fast
from base.MagicRest use rest_by
from base.PowermodNum use start_base
from base.Run use calling
from base.Cuts use prune
from base.Words use add, ashr, band, bxor, cut, digits, flipsign, lshr, mul, neg, rem, same_word, shl, sle, slt, sub, ult
from std.Path use refl, ◌≡◌

closed_1 : slt 64 1 (bxor 1 1) ≡ false
unfolding bxor slt
closed_1 = refl
closed_2 : slt 64 0 (bxor 0 0) ≡ false
unfolding bxor slt
closed_2 = refl
closed_3 : slt 64 8 8 ≡ false
unfolding slt
closed_3 = refl

abbrev pub S : ℕ → ℕ → ℕ → State
S x p m = calling [ powermod_fn, int 0 x, int 0 p, int 0 m ] []
-- |m| is known; the base is known too; the loop with products of 128 bits; the one with a multiplier; the search for the multiplier
abbrev pub sized : ℕ → ℕ → ℕ → ℕ → State
sized x p m n = run [ record { body = 230; pc = 99; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, some (int 0 x), none, some (int 0 m), none, none, none, none, none, some (int 8 n), none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub based : ℕ → ℕ → ℕ → ℕ → State
based b p m n = run [ record { body = 230; pc = 105; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, none, none, some (int 0 m), none, none, none, some (int 8 b), some (int 8 1), some (int 8 n), none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub wide_loop : ℕ → ℕ → ℕ → ℕ → ℕ → State
wide_loop b r p m n = run [ record { body = 230; pc = 174; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, none, none, some (int 0 m), none, none, none, some (int 8 b), some (int 8 r), some (int 8 n), none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub quick_loop : ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → Bool → ℕ → State
quick_loop b r p m d M f s = run [ record { body = 230; pc = 127; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, none, none, some (int 0 m), none, none, some (obj 204 (more (int 8 d) (more (int 8 M) (more (bool f) (more (int 14 s) empty))))), some (int 8 b), some (int 8 r), none, none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub quick_mid : ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → Bool → ℕ → State
quick_mid b r p m d M f s = run [ record { body = 230; pc = 140; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, none, none, some (int 0 m), none, none, some (obj 204 (more (int 8 d) (more (int 8 M) (more (bool f) (more (int 14 s) empty))))), some (int 8 b), some (int 8 r), none, none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub asks : ℕ → ℕ → ℕ → ℕ → State
asks b p m n = run [ record { body = 230; pc = 123; sps = [ ty 0 ]; vals = blank 245;
  slots = [ none, none, none, some (int 0 m), none, none, none, some (int 8 b), some (int 8 1), some (int 8 n), none, none, none, none, none, none, some (int 0 p), none, none ] } ]
abbrev pub seek : ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → ℕ → Bool → State
seek b p m d r2 q2 r1 q1 i nc hi lo f = run [ record { body = 180; pc = 69; sps = [ ty 8 ]; vals = blank 245;
  slots = [ some (ty 204), some (int 8 d), none, none, none, none, some (int 8 r2), some (int 8 q2), some (int 8 r1), some (int 8 q1), some (int 0 i), some (int 8 nc), none, some (int 8 hi), some (int 8 lo), some (bool f), none, none, none, none, none ] },
  record { body = 179; pc = 5; sps = []; slots = blank 2; vals = blank 6 }, record { body = 227; pc = 2; sps = []; slots = blank 2; vals = blank 3 },
  record { body = 230; pc = 125; sps = [ ty 0 ]; vals = blank 245;
    slots = [ none, none, none, some (int 0 m), none, none, none, some (int 8 b), some (int 8 1), none, none, none, none, none, none, none, some (int 0 p), none, none ] } ]
''')
def lem(name,vs,hyps,left,right,uses,ty={}):
    bind=''.join(f'({v} : {ty.get(v,"ℕ")}) → ' for v in vs.split())
    o(f"pub {name} : {bind}{''.join(h+' → ' for h in hyps)}{left} ≡ {right}\nunfolding same_word band\n{name} {vs}{''.join(f' h{i+1}' for i in range(len(hyps)))} = "+(f"rw ({', '.join(uses)}) refl" + (" steps 400000000" if name in BIG else "") if uses else 'refl')+'\n')
s0=['slt 64 p 0 ≡ false','eqb p 0 ≡ true']
lem('zero_throws','x p m',s0+['eqb m 0 ≡ true'],'fast 29 (S x p m)','raised (obj 17 empty)',['h2','h3'])
lem('zero_power','x p m',s0+['eqb m 0 ≡ false'],'fast 87 (S x p m)','done (int 0 (add 64 (rem 64 1 m) (cond (cond (slt 64 (bxor (rem 64 1 m) m) 0) (not (eqb (rem 64 1 m) 0)) false) m 0)))',['h2','h3'])
s1=['slt 64 p 0 ≡ false','eqb p 0 ≡ false','eqb m 1 ≡ ']
lem('by_one','x p m',s1[:2]+['eqb m 1 ≡ true'],'fast 38 (S x p m)','done (int 0 0)',['h2','h1','h3'])
s2=s1[:2]+['eqb m 1 ≡ false','eqb m 18446744073709551615 ≡ ']
lem('by_minus_one','x p m',s2[:3]+[s2[3]+'true'],'fast 43 (S x p m)','done (int 0 0)',['h2','h1','h3','h4'])
lem('to_sized','x p m',s2[:3]+[s2[3]+'false'],'prune [ ([ 2, 4, 10, 17 ], []) ] (fast 139 (S x p m))','sized x p m (flipsign 64 m m)',['h2','h1','h3','h4'])
lem('sized_throws','x p m n',['eqb n 0 ≡ true'],'fast 156 (sized x p m n)','raised (obj 17 empty)',['closed_1','h1'])
lem('to_based','x p m n',['eqb n 0 ≡ false'],'prune [ ([ 4, 8, 9, 10, 17 ], []) ] (fast 482 (sized x p m n))','based (start_base x n) p m n',['closed_1','h1','closed_2'])
sh='(cond (sle 64 0 2) (shl 64 8 2) (ashr 64 8 (neg 64 2)))'
o(f'abbrev pub legal : ℕ → Bool\nlegal n = not (ult (cond (sle 64 0 {sh}) (lshr 64 18446744073709551615 {sh}) (shl 64 18446744073709551615 (neg 64 {sh}))) n)\n')
z=lambda b,v: f'cond (sle 64 0 0) (eqb {v} 0) false ≡ {b}'
K='prune [ ([ 4, 8, 9, 10, 17 ], []) ]'
lem('not_legal','b p m n',['legal n ≡ false',z('false','b')],f'{K} (fast 649 (based b p m n))','wide_loop b 1 p m n',['h1','closed_3','h2'])
lem('few','b p m n',['legal n ≡ true','slt 64 (mul 64 2 8) p ≡ false',z('false','b')],f'{K} (fast 674 (based b p m n))','wide_loop b 1 p m n',['h1','h2','closed_3','h3'])
lem('rests_0','b p m n',['legal n ≡ false',z('true','b')],'fast 774 (based b p m n)','done (int 0 0)',['h1','closed_3','h2','closed_2','closed_2'])
lem('rests_0_few','b p m n',['legal n ≡ true','slt 64 (mul 64 2 8) p ≡ false',z('true','b')],'fast 799 (based b p m n)','done (int 0 0)',['h1','h2','closed_3','h3','closed_2','closed_2'])
lem('rests_0_many','b p m n',['legal n ≡ true','slt 64 (mul 64 2 8) p ≡ true',z('true','b')],'fast 800 (based b p m n)','done (int 0 0)',['h1','h2','closed_3','h3','closed_2','closed_2'])
Q='prune [ ([ 1, 2, 7, 8, 9, 10, 11, 12, 14, 15, 16 ], []), ([], []), ([], []), ([ 4, 8, 9, 17 ], []) ]'
lo='(cond (sle 64 0 (sub 64 64 1)) (shl 64 1 (sub 64 64 1)) (lshr 64 1 (neg 64 (sub 64 64 1))))'
nc='(sub 64 (sub 64 0 1) (sub 64 (sub 64 0 1) n % n))'
o(f'abbrev pub lowest : ℕ\nlowest = {lo}\nabbrev pub highest : ℕ\nhighest = sub 64 lowest 1\nabbrev pub first_nc : ℕ → ℕ\nfirst_nc n = {nc[1:-1]}\n')
lem('many','b p m n',['legal n ≡ true','slt 64 (mul 64 2 8) p ≡ true',z('false','b')],f'{K} (fast 673 (based b p m n))','asks b p m n',['h1','h2','closed_3','h3'])
lem('to_seek','b p m n',[z('false','n'),'eqb (first_nc n) 0 ≡ false','eqb n 0 ≡ false'],f'{Q} (fast 729 (asks b p m n))',
 'seek b p m n (sub 64 highest (mul 64 (highest / n) n)) (highest / n) (sub 64 lowest (mul 64 (lowest / first_nc n) (first_nc n))) (lowest / first_nc n) (sub 64 64 1) (first_nc n) highest lowest false',
 ['closed_3','h1','closed_1','closed_1','closed_2','closed_1','h3','h2','h3'])
vs='b p m d r2 q2 r1 q1 i nc hi lo f'
for u1 in (0,1):
  for u2 in (0,1):
    q='(add 64 (add 64 q1 q1) 1)' if u1 else '(add 64 q1 q1)'; r='(sub 64 (add 64 r1 r1) nc)' if u1 else '(add 64 r1 r1)'
    w='(add 64 (add 64 q2 q2) 1)' if u2 else '(add 64 q2 q2)'; t='(sub 64 (add 64 (add 64 r2 r2) 1) d)' if u2 else '(add 64 (add 64 r2 r2) 1)'
    g=f"(cond f true (not (ult q2 {'hi' if u2 else 'lo'})))"; dl=f'(sub 64 (sub 64 d 1) {t})'; b=['false','true']
    H=[f'not (ult r1 (sub 64 nc r1)) ≡ {b[u1]}',f'not (ult (add 64 r2 1) (sub 64 d r2)) ≡ {b[u2]}','slt 64 (add 64 i 1) (mul 64 2 64) ≡ true']
    U=['h1']+['closed_1']*(1+u1)+['h2']+['closed_1']*(2+u2)+['h3','h4']; ex=57*(u1+u2); s='seek '+vs; ty={'f':'Bool'}
    on=f'seek b p m d {t} {w} {r} {q} (add 64 i 1) nc hi lo {g}'
    off=f'quick_loop b 1 p m d (add 64 {w} 1) {g} (cut 8 (sub 64 (sub 64 (add 64 i 1) 64) (cond {g} 1 0)))'
    L='prune [ ([ 4, 7, 8, 9, 17 ], []) ]'; n=f"{'up' if u1 else 'down'}_{'up' if u2 else 'down'}"
    lem(n+'_less',vs,H+[f'ult {q} {dl} ≡ true'],f'{Q} (fast {265+ex} ({s}))',on,U,ty)
    H2=H+[f'ult {q} {dl} ≡ false']
    lem(n+'_same',vs,H2+[f'eqb {q} {dl} ≡ true',z('true',r)],f'{Q} (fast {418+ex} ({s}))',on,U+['h5','closed_3','h6'],ty)
    lem(n+'_more',vs,H2+[f'eqb {q} {dl} ≡ false'],f'{L} (fast {438+ex} ({s}))',off,U+['h5','closed_1'],ty)
    lem(n+'_rest',vs,H2+[f'eqb {q} {dl} ≡ true',z('false',r)],f'{L} (fast {585+ex} ({s}))',off,U+['h5','closed_3','h6','closed_1'],ty)
o('abbrev pub half : ℕ → ℕ\nhalf p = cond (sle 64 0 1) (ashr 64 p 1) (shl 64 p (neg 64 1))\n')
od='not (eqb (bit_and p 1) 0) ≡ '
def loop(pre,vs,st,ks,he,ho,br,rr,mid,keep,ty={}):
    a,b_,c,e1=ks; W=f'{pre}_loop'
    lem(pre+'_even',vs,[od+'false','eqb (half p) 0 ≡ false']+he(0),f'prune [ ({keep}, []) ] (fast {a} ({W} {vs}))',f'{W} {br} r (half p) {st}',['h1','h2']+mid[0],ty)
    H=[od+'true']+ho
    n=len(ho)
    hh=[f'h{i+1}' for i in range(1+n)]
    lem(pre+'_odd',vs,H+['eqb (half p) 0 ≡ false']+he(1),f'prune [ ({keep}, []) ] (fast {b_} ({W} {vs}))',f'{W} {br} {rr} (half p) {st}',mid[1],ty)
    E=H+['eqb (half p) 0 ≡ true',f'slt 64 {rr} (bxor {rr} {rr}) ≡ false']
    U=mid[2]
    k=len(E)
    lem(pre+'_end_0',vs,E+[f'eqb {rr} 0 ≡ true'],f'fast {c+85} ({W} {vs})',f'done (int 0 {rr})',U+[f'h{k+1}'],ty)
    lem(pre+'_end_plus',vs,E+[f'eqb {rr} 0 ≡ false','slt 64 0 m ≡ true'],f'fast {c+93} ({W} {vs})',f'done (int 0 {rr})',U+[f'h{k+1}',f'h{k+2}'],ty)
    lem(pre+'_end_minus',vs,E+[f'eqb {rr} 0 ≡ false','slt 64 0 m ≡ false'],f'fast {c+98} ({W} {vs})',f'done (int 0 (add 64 {rr} m))',U+[f'h{k+1}',f'h{k+2}'],ty)
B='(mul 128 b b % n)'; R='(mul 128 r b % n)'
loop('wide','b r p m n','m n',(464,669,464,0),lambda j:([] if j else ['eqb n 0 ≡ false'])+[f'eqb {B} (cut 64 {B}) ≡ true'],['eqb n 0 ≡ false',f'eqb {R} (cut 64 {R}) ≡ true'],f'(cut 64 {B})',f'(cut 64 {R})',
  (['h3','h4'],['h1','h2','h3','h4','h2','h5'],['h1','h2','h3','h4','h5']),'[ 4, 8, 9, 10, 17 ]')
T={'f':'Bool'}; V='b r p m d M f s'; k4='prune [ ([ 4, 7, 8, 9, 17 ], []) ]'
lem('quick_even',V,[od+'false'],f'{k4} (fast 21 (quick_loop {V}))',f'quick_mid {V}',['h1'],T)
lem('quick_odd',V,[od+'true'],f'{k4} (fast 884 (quick_loop {V}))','quick_mid b (rest_by d M f s (mul 64 r b)) p m d M f s',['h1','closed_3'],T)
lem('quick_on',V,['eqb (half p) 0 ≡ false'],f'{k4} (fast 1101 (quick_mid {V}))','quick_loop (rest_by d M f s (mul 64 b b)) r (half p) m d M f s',['h1','closed_3'],T)
E=['eqb (half p) 0 ≡ true','slt 64 r (bxor r r) ≡ false']
lem('quick_end_0',V,E+['eqb r 0 ≡ true'],f'fast 324 (quick_mid {V})','done (int 0 r)',['h1','h2','h3'],T)
lem('quick_end_plus',V,E+['eqb r 0 ≡ false','slt 64 0 m ≡ true'],f'fast 332 (quick_mid {V})','done (int 0 r)',['h1','h2','h3','h4'],T)
lem('quick_end_minus',V,E+['eqb r 0 ≡ false','slt 64 0 m ≡ false'],f'fast 337 (quick_mid {V})','done (int 0 (add 64 r m))',['h1','h2','h3','h4'],T)
open('src/PowermodSteps.antt','w').write('\n'.join(O))
