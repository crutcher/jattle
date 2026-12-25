# A random loop as text, and a maker of its arguments (n, variant).
const CFG = Ref{Any}((nan=true,))
mutable struct RG; rng; carried; locals; fuel::Int; depth::Int; inner::Int; ivars; writes; end
r_(g, xs) = rand(g.rng, xs); p_(g, x) = rand(g.rng) < x
const RD = Dict(:F => "a", :I => "c", :J => "d", :U => "e", :H => "h", :B => "o")   # arrays read
const WR = Dict(:F => "r", :I => "q", :J => "w", :U => "z", :B => "m")             # arrays written (also read)
const TN = Dict(:F => "Float64", :I => "Int", :J => "Int32", :U => "UInt8", :H => "Float32", :B => "Bool")
function idx(g)
    v = r_(g, g.ivars)
    k = rand(g.rng, 1:20)
    k <= 9 ? "i" : k <= 11 ? "max(i-$(r_(g,(1,2,9,100))),1)" : k <= 13 ? "min(i+$(r_(g,(1,3,20))),n)" : k == 14 ? "mod1($(ex(g,:I,1)),n)" : k == 15 ? "$(r_(g,(1,"n")))" : k == 16 ? "n+1-i" : k == 17 ? "mod1(c[i],n)" : k == 18 ? "min($v,n)" : k == 19 ? "i-($(ex(g,:B,1)))" : "(i+1)>>1"
end
function ex(g, T, d)
    vs = [n for (n, t) in g.carried if t == T]; append!(vs, [n for (n, t) in g.locals if t == T]); T == :I && append!(vs, g.ivars)
    if d <= 0 || p_(g, 0.12)
        k = rand(g.rng, 1:10)
        k <= 5 && !isempty(vs) && return r_(g, vs)
        k <= 7 && haskey(RD, T) && return "$(RD[T])[$(k <= 6 ? "i" : idx(g))]"
        k == 8 && haskey(WR, T) && return "$(WR[T])[$(idx(g))]"
        k == 9 && T == :F && return "x"; k == 9 && T == :I && return "k"
        T == :F && return r_(g, ("0.5", "1.0", "-2.0", "0.0", "3.25", "1e-3", "-0.0")); T == :H && return r_(g, ("0.5f0", "2f0", "-1f0"))
        T == :I && return r_(g, ("0", "1", "-1", "2", "3", "7", "64")); T == :J && return r_(g, ("Int32(1)", "Int32(-3)", "Int32(100)")); T == :U && return r_(g, ("0x01", "0x80", "0x07"))
        return r_(g, ("true", "false", "o[i]"))
    end
    e(t) = ex(g, t, d - 1)
    k = rand(g.rng, 1:22)
    if T == :F
        k <= 9 && return "($(e(:F)) $(r_(g, ("+", "-", "*"))) $(e(:F)))"
        k == 10 && return "($(e(:F)) / $(e(:F)))"; k == 11 && return "abs($(e(:F)))"; k == 12 && return "sqrt($(p_(g,0.8) ? "abs(" * e(:F) * ")" : e(:F)))"
        k == 13 && return "min($(e(:F)), $(e(:F)))"; k == 14 && return "max($(e(:F)), $(e(:F)))"; k == 15 && return "Float64($(e(r_(g, (:I, :J, :U, :H, :B)))))"
        k == 16 && return "ifelse($(e(:B)), $(e(:F)), $(e(:F)))"; k == 17 && return "($(e(:B)) ? $(e(:F)) : $(e(:F)))"
        k == 18 && return "$(r_(g, ("floor", "ceil", "trunc", "round")))($(e(:F)))"; k == 19 && return "-($(e(:F)))"; k == 20 && return "copysign($(e(:F)), $(e(:F)))"
        k == 21 && return "s[$(idx(g))].x"; return "($(e(:F)))^2"
    elseif T == :H
        k <= 12 && return "($(e(:H)) $(r_(g, ("+", "-", "*", "/"))) $(e(:H)))"; k <= 15 && return "Float32($(e(r_(g, (:F, :I, :J)))))"; k <= 18 && return "($(e(:B)) ? $(e(:H)) : $(e(:H)))"
        k == 19 && return "abs($(e(:H)))"; k == 20 && return "max($(e(:H)), $(e(:H)))"; return "h[$(idx(g))]"
    elseif T == :I
        k <= 7 && return "($(e(:I)) $(r_(g, ("+", "-", "*"))) $(e(:I)))"; k == 8 && return "($(e(:I)) $(r_(g, ("&", "|", "⊻"))) $(e(:I)))"
        k == 9 && return "($(e(:I)) $(r_(g, ("<<", ">>", ">>>"))) $(r_(g, ("1", "3", "($(e(:I)) & 63)", "$(e(:I))"))))"
        k == 10 && return "$(r_(g, ("mod", "rem", "div", "fld")))($(e(:I)), $(r_(g, ("7", "3", "16", "-5", e(:I)))))"
        k == 11 && return "Int($(e(r_(g, (:J, :U, :B)))))"; k == 12 && return "($(e(:B)) ? $(e(:I)) : $(e(:I)))"; k == 13 && return "abs($(e(:I)))"
        k == 14 && return "min($(e(:I)), $(e(:I)))"; k == 15 && return "max($(e(:I)), $(e(:I)))"; k == 16 && return "trunc(Int, $(e(:F)))"; k == 17 && return "count_ones($(e(r_(g,(:I,:J,:U)))))"
        k == 18 && return "$(r_(g, ("leading_zeros", "trailing_zeros")))($(e(r_(g,(:I,:J,:U)))))"; k == 19 && return "Int(s[$(idx(g))].k)"; k == 20 && return "$(p_(g,0.3) ? "Base.checked_add" : "Base.checked_mul")($(e(:I)), $(e(:I)))"
        k == 21 && return "round(Int, clamp($(e(:F)), -1e6, 1e6))"; return "c[$(idx(g))]"
    elseif T == :J
        k <= 9 && return "($(e(:J)) $(r_(g, ("+", "-", "*"))) $(e(:J)))"; k <= 11 && return "($(e(:I)) % Int32)"; k == 12 && return "Int32($(e(:I)))"; k == 13 && return "($(e(:B)) ? $(e(:J)) : $(e(:J)))"
        k == 14 && return "($(e(:J)) >> $(r_(g, ("2", "31", "40", "(i & 15)"))))"; k == 15 && return "($(e(:J)) << $(r_(g, ("2", "31", "40", "(i & 15)"))))"; k == 16 && return "($(e(:J)) >>> $(r_(g, ("2", "31", "40"))))"
        k == 17 && return "div($(e(:J)), $(r_(g, ("Int32(3)", e(:J)))))"; k == 18 && return "abs($(e(:J)))"; k == 19 && return "($(e(:J)) & $(e(:J)))"; k == 20 && return "bswap($(e(:J)))"; return "d[$(idx(g))]"
    elseif T == :U
        k <= 9 && return "($(e(:U)) $(r_(g, ("+", "-", "*", "⊻", "&"))) $(e(:U)))"; k <= 12 && return "($(e(:I)) % UInt8)"; k == 13 && return "UInt8($(e(:I)))"; k == 14 && return "($(e(:B)) ? $(e(:U)) : $(e(:U)))"
        k == 15 && return "($(e(:U)) >> $(r_(g, ("2", "7", "9"))))"; k == 16 && return "($(e(:U)) << $(r_(g, ("2", "7", "9"))))"; k == 17 && return "div($(e(:U)), $(r_(g, ("0x03", e(:U)))))"; return "e[$(idx(g))]"
    else
        k <= 5 && return "($(e(:F)) $(r_(g, ("<", "<=", ">", "==", "!="))) $(e(:F)))"; k <= 10 && return "($(e(:I)) $(r_(g, ("<", "<=", ">", "==", "!=", ">="))) $(e(:I)))"
        k == 11 && return "($(e(:J)) $(r_(g, ("<", "<=", "=="))) $(e(:J)))"; k == 12 && return "($(e(:U)) $(r_(g, ("<", "<=", "=="))) $(e(:U)))"; k == 13 && return "($(e(:H)) $(r_(g, ("<", "<=", "=="))) $(e(:H)))"
        k <= 15 && return "($(e(:B)) $(r_(g, ("&&", "||", "&", "|", "⊻"))) $(e(:B)))"; k == 16 && return "!$(e(:B))"; k == 17 && return "isodd($(e(:I)))"; k == 18 && return "isnan($(e(:F)))"; k == 19 && return "isless($(e(:F)), $(e(:F)))"
        k == 20 && return "s[$(idx(g))].b"; k == 21 && return "(-3 <= $(e(:I)) < 9)"; return "o[$(idx(g))]"
    end
end
function stmts(g, m, ind)
    out = String[]
    for _ in 1:m; append!(out, stmt(g, ind)); end
    out
end
function stmt(g, ind)
    g.fuel -= 1; k = rand(g.rng, 1:30); D = 2
    asn() = begin
        (n, t) = r_(g, [collect(g.carried); collect(g.locals)]); ["$ind$n = $(ex(g, t, D))"]
    end
    if k <= 6 || g.fuel < 0
        (n, t) = r_(g, collect(g.carried)); op = t == :F ? r_(g, ("+", "+", "-", "*")) : t == :I ? r_(g, ("+", "+", "-", "*", "⊻", "|")) : t == :B ? "⊻" : r_(g, ("+", "-", "*"))
        return ["$ind$n = $(p_(g,0.85) ? "$n $op $(ex(g, t, D))" : ex(g, t, D))"]
    elseif k <= 9; return asn()
    elseif k <= 15
        T = r_(g, (:F, :F, :F, :I, :I, :J, :U, :B)); push!(g.writes, T); return ["$ind$(WR[T])[$(p_(g, 0.7) ? "i" : idx(g))] = $(ex(g, T, 3))"]
    elseif k <= 20 && g.depth < 3
        g.depth += 1; o = ["$(ind)if $(ex(g, :B, 2))"]; append!(o, stmts(g, rand(g.rng, 1:2), ind * "  "))
        p_(g, 0.3) && (push!(o, "$(ind)elseif $(ex(g, :B, 1))"); append!(o, stmts(g, 1, ind * "  "))); p_(g, 0.5) && (push!(o, "$(ind)else"); append!(o, stmts(g, rand(g.rng, 1:2), ind * "  ")))
        push!(o, "$(ind)end"); g.depth -= 1; return o
    elseif k <= 23 && g.depth < 3 && g.inner < 2
        g.depth += 1; g.inner += 1; j = "j$(g.inner)"; push!(g.ivars, j)
        o = if p_(g, 0.6)
            ["$(ind)for $j in $(r_(g, ("1:3", "1:mod($(ex(g,:I,1)), 6)", "0:(i & 3)", "max(i-3,1):i", "1:2:mod(c[i],12)", "mod(c[i],5):-1:0", "1:k")))"]
        else
            ["$(ind)$j = 0", "$(ind)while $j < $(r_(g, ("mod(c[i], 9)", "5", "k"))) && $(ex(g, :B, 1))", "$(ind)  $j += 1"]
        end
        append!(o, stmts(g, rand(g.rng, 1:3), ind * "  ")); push!(o, "$(ind)end"); pop!(g.ivars); g.depth -= 1; g.inner -= 1; return o
    elseif k <= 25; return ["$ind$(ex(g, :B, 2)) && $(r_(g, ("continue", "break", "continue")))"]
    elseif k == 26 && g.inner == 0; return ["$ind$(ex(g, :B, 2)) && ($(ex(g,:F,0)) > 2.5) && return ($(join(sort([n for (n, _) in g.carried]), ", ")), i)"]
    elseif k == 27; return ["$ind$(ex(g, :B, 2)) && ($(ex(g,:F,0)) > 2.5) && throw(ArgumentError(\"x\"))"]
    elseif k == 28; (n, t) = r_(g, collect(g.locals)); T = t; t2 = r_(g, collect(g.carried)); return ["$(ind)$n, $(t2[1]) = $(ex(g, t, 1)), $(ex(g, t2[2], 1))"]
    else return asn() end
end
function randomloop(seed)
    rng = Xoshiro(seed); ts = (:F, :F, :I, :I, :J, :U, :B, :H)
    g = RG(rng, Dict{String,Symbol}(), Dict{String,Symbol}(), 14, 0, 0, ["i"], Set{Symbol}())
    for k in 1:rand(rng, 1:3); g.carried["s$k"] = rand(rng, ts); end; for k in 1:rand(rng, 1:2); g.locals["t$k"] = rand(rng, ts); end
    zero_(t) = t == :B ? "false" : t == :F ? rand(rng, ("0.0", "1.0")) : "$(TN[t])($(rand(rng, 0:1)))"
    body = stmts(g, rand(rng, 2:5), "    "); w = join(sort(["$n" for n in keys(g.carried)]), ", ")
    hd = rand(rng, ("for i in 1:n", "for i in 1:n", "for i in 1:n", "for i in n:-1:1", "for i in 2:n", "for i in 1:2:n", "i = 0\n  while i < n\n    i += 1"))
    src = "function (a, c, d, e, h, o, s, r, q, w, z, m, x, k)\n  n = length(a)\n" * join("  $n = $(zero_(t))\n" for (n, t) in sort(collect(g.carried))) * (startswith(hd, "i") ? "  " : "  ") * hd * "\n" *
        join("    $n = $(zero_(t))\n" for (n, t) in sort(collect(g.locals))) * join(body, "\n") * "\n  end\n  ($w, 0)\nend"
    src, (n, v) -> mkargs(seed, n, v)
end
function mkargs(seed, n, v)
    rng = Xoshiro(hash((seed, n, v)))
    a = [round(randn(rng) * 4; digits=2) for _ in 1:n]; c = rand(rng, v == 1 ? (0:12) : (-20:40), n); d = rand(rng, Int32(-50):Int32(50), n); e = rand(rng, 0x00:0x20, n); h = [Float32(round(randn(rng); digits=1)) for _ in 1:n]; o = rand(rng, Bool, n)
    s = [P(randn(rng), rand(rng, Int32(-5):Int32(9)), rand(rng, Bool)) for _ in 1:n]
    if v == 1; a = abs.(a) .+ 0.5; d = abs.(d); end
    if v >= 2; for _ in 1:(v == 2 ? 1 : max(1, n ÷ 10)); p = rand(rng, 1:n)
        a[p] = rand(rng, (NaN, -0.0, 0.0, Inf, -Inf, 1e300, -1e18)); c[p] = rand(rng, (typemin(Int), typemax(Int), 0, -1, 300)); d[p] = rand(rng, (typemin(Int32), typemax(Int32), Int32(0), Int32(-1))); e[p] = rand(rng, (0xff, 0x80, 0x00)); h[p] = rand(rng, (NaN32, -0f0, Inf32)); end; end
    (a, c, d, e, h, o, s, [round(randn(rng); digits=2) for _ in 1:n], rand(rng, -9:9, n), rand(rng, Int32(-9):Int32(9), n), rand(rng, UInt8, n), rand(rng, Bool, n), v == 1 ? 0.75 : -1.5, v == 1 ? 3 : rand(rng, 0:5))
end
