[x for x in xs]
[x for x = xs]
[x for x in xs if p(x)]
[x for x in xs if x > 0 && x < 10]
[x + y for x in xs, y in ys]
[x + y for x = xs, y = ys]
[x + y for x in xs for y in ys]
[x + y for x in xs for y in ys if x < y]
[x + y for x in xs if p(x) for y in ys]
[x + y for x in xs if p(x) for y in ys if q(y)]
[x for x in xs, y in ys if x < y]
[(x, y) for x in xs, y in ys]
[x for (i, x) in enumerate(xs)]
[x => y for (x, y) in zip(xs, ys)]
[f(x) for x in 1:10]
[x^2 for x in 1:3]
[[y for y in x] for x in xs]
[x for x in xs for _ in 1:2]
[a for a in b, c in d, e in f]
[a for a in b for c in d for e in f]
[x for outer x in xs]
[x for x::T in xs]
[x
 for x in xs]
[x for x in xs
 if p(x)]
(x for x in xs)
(x for x in xs if p(x))
(x + y for x in xs, y in ys)
(x + y for x in xs for y in ys)
((x, y) for x in xs for y in ys if x != y)
f(x for x in xs)
f(x for x in xs if p(x))
f(x for x in xs, y in ys)
f(a, (x for x in xs))
f((x for x in xs), a)
f(x for x in xs; k = 1)
sum(x^2 for x in 1:10 if isodd(x))
Dict(k => v for (k, v) in d)
T[x for x in xs]
T[x for x in xs if p(x)]
Float64[x / 2 for x in xs]
a = [x for x in xs]
[x for x in xs]'
(x for x in xs)...
[(x for x in xs)...]
[x ? a : b for x in xs]
[if x a else b end for x in xs]
[x for x in (a, b)]
[x for x in [1, 2]]
[x for x in a:b]
