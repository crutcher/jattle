# Registers, and the program as numbers. Columns are shared as soon as they are free, so that few of them stay in the cache.
module Encode
using ..Gen
import ..Gen: G, R, Label

struct Program
    code::Vector{UInt32}; ncode::Int; ns::Int; nb::Int; nv::Int
    consts::Vector{UInt64}; first::Int; inputs::Vector{Any}; outs::Vector{UInt32}; sites::Vector{Any}
    text::Vector{String}; cost::Float64
end

function encode(g::G, outs::Vector{R}, names)
    first_ = Dict{R,Int}(); last_ = Dict{R,Int}()
    see(r, p) = (first_[r] = min(get(first_, r, p), p); last_[r] = max(get(last_, r, 0), p))
    for (p, i) in enumerate(g.code), a in i; a isa R && see(a, p); end
    for (r, p) in g.keep; see(r, p); end
    for r in keys(first_), _ in 1:3, (a, b, _) in g.spans
        first_[r] < a && last_[r] >= a && last_[r] < b && (last_[r] = b)
    end
    at = Dict{R,Int}(); ns = 1
    consts = sort(collect(g.consts); by=x -> x[2].id)
    for (_, r) in consts; at[r] = ns; ns += 1; end
    first_input = ns; inputs = sort(collect(g.inputs); by=x -> x[2].id)
    for (_, r) in inputs; at[r] = ns; ns += 1; end
    for r in sort([r for r in keys(first_) if r.cls === :s && !haskey(at, r)]; by=r -> r.id); at[r] = ns; ns += 1; end
    nb = 0; for r in keys(first_); r.cls === :b || continue; at[r] = ns + nb; nb += 1; end
    base = ns + nb; nv = 0; free = Int[]; ends = Tuple{Int,Int}[]
    for r in keys(first_); if r.cls === :p; at[r] = base + nv; nv += 1; elseif r.cls === :ids; at[r] = base + nv; nv += 2; end; end
    for r in sort([r for r in keys(first_) if r.cls === :v]; by=r -> (first_[r], r.id))
        p = first_[r]; i = p <= length(g.code) ? g.code[p] : Any[""]
        same = i[1] isa Int || i[1] == "LDG"           # it reads a lane before it writes it
        for k in reverse(eachindex(ends)); (e, c) = ends[k]; (e < p || e == p && same) || continue; push!(free, c); deleteat!(ends, k); end
        c = isempty(free) ? (nv += 1; base + nv - 1) : pop!(free)
        at[r] = c; push!(ends, (last_[r], c))
    end
    n = length(g.code); code = zeros(UInt32, 8, n); text = String[]
    back = Dict(v => k for (k, v) in names)
    for (p, i) in enumerate(g.code)
        code[1, p] = i[1] isa Int ? i[1] : names[i[1]]
        for (k, a) in enumerate(i[2:end])
            code[k+1, p] = a isa R ? at[a] : a isa Label ? a.at - 1 : a isa String ? names[a] : a isa Integer ? a % UInt32 : error("operand $a")
        end
        push!(text, string(p - 1, ": ", i[1] isa Int ? family(names, i[1]) : i[1], " ", join([a isa R ? "$(a.cls)$(at[a])" : a isa Label ? "->$(a.at-1)" : string(a) for a in i[2:end]], " ")))
    end
    Program(vec(code), n, ns, nb, nv, UInt64[c[1] for c in consts], first_input, Any[k for (k, _) in inputs], UInt32[at[r] for r in outs], copy(g.sites), text, cost(g, names))
end
family(names, op) = (best = ("", -1); for (k, v) in names; startswith(k, "v_") && v <= op && v > best[2] && (best = (k, v)); end; "$(best[1])+$(op - best[2])")

# Nanoseconds, roughly, on the M2: an instruction's dispatch, and its work for each lane. One rule for all loops.
const LANE = Dict("LDC" => 0.05, "LDG" => 0.6, "STC" => 0.15, "STG" => 0.8, "FOLD" => 0.9, "GFOLD" => 1.2, "VFOLD" => 0.1, "CAPV" => 0.15, "CAPS" => 0.1, "CAPB" => 0.1, "PK" => 0.1, "PKB" => 0.1)
function cost(g::G, names)
    names_ = names; total = 0.0
    slow = Set{Int}(); for f in ("sdiv", "udiv", "srem", "urem"); for k in 0:2; push!(slow, names["v_"*f] + k); end; end
    for k in 12:14; push!(slow, names["v_f2"] + k, names["v_h2"] + k); end; push!(slow, names["v_sqrt"], names["v_hsqrt"])
    for (p, i) in enumerate(g.code)
        times = 1.0; lanes = 1.0; serial = false
        for (a, b, t) in g.spans
            a <= p <= b || continue
            if p == a; continue; end
            o = g.code[a][1]
            if o == "BLOCK"; times *= ceil(t / 512); lanes = min(t, 512.0); elseif o == "SER"; serial = true; else times *= t; end
        end
        op = i[1]
        c = serial ? 1.3 * lanes : op isa Int ? 3 + lanes * (op in slow ? 0.5 : 0.16) : haskey(LANE, op) ? 4 + lanes * LANE[op] : op == "BLOCK" ? 40.0 : op == "VLOOP" ? 40.0 : 1.5
        total += times * c
    end
    total
end
end
