# Plain numerical loops: places that move evenly along vectors and matrices, short nests, sums, few branches. No oddities.
mutable struct RG; rng; sums; tmps; iv; cv; depth::Int; end
r_(g, xs) = rand(g.rng, xs); p_(g, x) = rand(g.rng) < x
vix(g) = (i = r_(g, g.iv); k = rand(g.rng, 1:12); k <= 6 ? i : k == 7 ? "$i-1" : k == 8 ? "$i+1" : k == 9 ? "$i-$(r_(g, (2, 7, 9, 100)))" : k == 10 ? "$i+$(r_(g, (2, 9, 64)))" : k == 11 ? "n+201-$i" : "$i+k")
function mix(g); i = r_(g, g.iv); j = r_(g, g.cv); k = rand(g.rng, 1:8); k <= 4 ? "$i,$j" : k == 5 ? "$i-1,$j" : k == 6 ? "$i+1,$j" : k == 7 ? "$i,$j-1" : "$i,$j+1"; end
function fx(g, d)
    if d <= 0 || p_(g, 0.2)
        k = rand(g.rng, 1:10)
        return k <= 3 ? "a[$(vix(g))]" : k <= 5 ? "r[$(vix(g))]" : k == 6 && !isempty(g.tmps) ? r_(g, g.tmps) : k == 7 && !isempty(g.sums) ? r_(g, g.sums) : k == 8 && !isempty(g.cv) ? "A[$(mix(g))]" : k == 9 ? "x" : r_(g, ("0.5", "2.0", "1.0"))
    end
    k = rand(g.rng, 1:14)
    k <= 5 ? "($(fx(g, d-1)) + $(fx(g, d-1)))" : k <= 8 ? "($(fx(g, d-1)) * $(fx(g, d-1)))" : k <= 10 ? "($(fx(g, d-1)) - $(fx(g, d-1)))" : k == 11 ? "abs($(fx(g, d-1)))" : k == 12 ? "max($(fx(g, d-1)), $(fx(g, d-1)))" : k == 13 ? "($(fx(g, d-1)) > $(fx(g, d-1)) ? $(fx(g, d-1)) : $(fx(g, d-1)))" : "$(fx(g, d-1)) / (1.0 + $(fx(g, d-1))^2)"
end
function st(g, ind)
    k = rand(g.rng, 1:16)
    if k <= 4; return ["$(ind)r[$(p_(g, 0.6) ? r_(g, g.iv) : vix(g))] $(r_(g, ("=", "=", "+="))) $(fx(g, 2))"]
    elseif k <= 6 && !isempty(g.cv); return ["$(ind)A[$(p_(g, 0.6) ? r_(g, g.iv) * "," * r_(g, g.cv) : mix(g))] $(r_(g, ("=", "+=", "*="))) $(fx(g, 1))"]
    elseif k <= 10; return ["$(ind)$(r_(g, g.sums)) $(r_(g, ("+=", "+=", "+=", "-=", "*=", "="))) $(fx(g, 2))"]
    elseif k == 11; t = "t$(length(g.tmps) + 1)"; o = "$(ind)$t = $(fx(g, 2))"; push!(g.tmps, t); return [o]
    elseif k == 12; n0 = length(g.tmps); o = ["$(ind)if $(fx(g, 1)) > $(fx(g, 1))"; st(g, ind * "  ")]; resize!(g.tmps, n0); return [o; "$(ind)end"]
    elseif k == 13; return ["$(ind)q[$(r_(g, g.iv))] = c[$(vix(g))] $(r_(g, ("+", "*", "-"))) $(r_(g, g.iv))"]
    elseif k == 14; return ["$(ind)$(fx(g, 1)) > $(r_(g, ("5.0", "50.0"))) && $(r_(g, ("break", "continue")))"]
    elseif g.depth < 2
        g.depth += 1; v = "j$(g.depth)"; short = p_(g, 0.6); n0 = length(g.tmps)
        push!(short ? g.cv : g.iv, v)
        o = ["$(ind)for $v in $(short ? r_(g, ("2:4", "2:m-1", "3:4")) : r_(g, ("i:i+5", "101:109", "i-4:i")))"]
        for _ in 1:rand(g.rng, 1:2); append!(o, st(g, ind * "  ")); end
        pop!(short ? g.cv : g.iv); resize!(g.tmps, n0); g.depth -= 1; return [o; "$(ind)end"]
    else return ["$(ind)$(r_(g, g.sums)) += $(fx(g, 1))"]; end
end
function randomloop(seed)
    rng = Xoshiro(seed); g = RG(rng, ["s$k" for k in 1:rand(rng, 1:2)], String[], ["i"], rand(rng) < 0.4 ? ["2"] : String[], 0)
    body = reduce(vcat, [st(g, "    ") for _ in 1:rand(rng, 1:4)])
    hd = rand(rng, ("101:100+n", "101:100+n", "101:100+n", "n+100:-1:101", "101:2:100+n", "101:3:100+n"))
    "function (a, r, A, c, q, x, k)\n  n = length(a) - 200; m = size(A, 2)\n" * join("  $s = $(rand(rng, ("0.0", "1.0")))\n" for s in g.sums) * "  for i in $hd\n" * join(body, "\n") * "\n  end\n  ($(join(g.sums, ", ")), 0)\nend", (n, v) -> mkargs(seed, n, v)
end
function mkargs(seed, n, v)
    rng = Xoshiro(hash((seed, n, v))); v_(n...) = round.(randn(rng, n...) .* 2; digits=2)
    (v_(n+200), v_(n+200), v_(n+200, 5), rand(rng, -9:9, n+200), rand(rng, -9:9, n+200), 0.75, v == 0 ? 0 : v == 1 ? -3 : v == 2 ? 2 : 40)
end
