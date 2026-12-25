# Small loops that test one thing each: not part of the set, only of the translator's own test.
module LoopSet
xs(n) = [0.001 + 7.77 * mod(i * 0.6180339887498949, 1.0) for i in 1:n]
for (n, ex) in (
    (:Exp, :(exp(v - 4))),
    (:Exp2, :(exp(-0.03125 * v))),
    (:Exp3, :(exp(-v^2 / 2))),
    (:Log, :(log(v))),
    (:LogNear, :(log(1 + (v - 4) / 100))),
    (:Sin, :(sin(v))),
    (:Cos, :(cos(100v))),
    (:Pow4, :(v^4)),
    (:Pow5, :(v^5)),
    (:PowF, :(v^1.7)),
    (:Tanh, :(tanh(v))),
    (:Hyp, :(hypot(v, 1.5))),
    (:Div, :(1.0 / (1 + v))),
    (:Atan, :(atan(v))),
    (:Round, :(round(v * 10))),
    (:Mod, :(mod(v, 0.7))),
)
    @eval module $n
        using ..LoopSet: xs
        f(y, x) = (for i in eachindex(y, x); @inbounds v = x[i]; y[i] = $ex; end; nothing)
        args(n) = (zeros(n), xs(n))
    end
end
module Swap
using ..LoopSet: xs
f(a) = (n = length(a); for i in 1:n-1; if a[i] > a[i+1]; a[i], a[i+1] = a[i+1], a[i]; end; end; nothing)
args(n) = (xs(n),)
end
module Reverse
f(a) = (i = 1; j = length(a); while i < j; t = a[i]; a[i] = a[j]; a[j] = t; i += 1; j -= 1; end; nothing)
args(n) = (collect(1:n),)
end
module SwapRows
f(a, k, l) = (for i in axes(a, 2); t = a[k, i]; a[k, i] = a[l, i]; a[l, i] = t; end; nothing)
args(n) = (reshape(collect(1.0:2n), 2, n), 1, 2)
end
const ENTRIES = [Exp, Exp2, Exp3, Log, LogNear, Sin, Cos, Pow4, Pow5, PowF, Tanh, Hyp, Div, Atan, Round, Mod, Swap, Reverse, SwapRows]
end
