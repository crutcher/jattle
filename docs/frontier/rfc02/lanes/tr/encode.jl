# Registers, and the program as numbers. Columns are shared as soon as they are free, so that few of them stay in the cache.
module Encode
using ..Gen
import ..Gen: G, R, Label

struct Program
    code::Vector{UInt32}; ncode::Int; ns::Int; nb::Int; nv::Int
    consts::Vector{UInt64}; first::Int; inputs::Vector{Any}; outs::Vector{UInt32}; sites::Vector{Any}
    text::Vector{String}; cost::Float64
end

"""
A branch may pack its lanes. Then every column that it reads from outside has to be packed too, and no column that it makes may be read after it,
except through `SCAT`. If the program breaks this, refuse it.
"""
function packs!(g::G)
    col(a) = a isa R && a.cls in (:v, :p, :b)
    first_ = Dict{R,Int}(); last_ = Dict{R,Int}(); for (p, i) in enumerate(g.code), a in i; col(a) || continue; get!(first_, a, p); last_[a] = p; end
    for (p, i) in enumerate(g.code)
        i[1] == "ARM" || continue
        pack, e = i[5].at, i[2].at; packed = Set{R}(g.code[q][2] for q in pack:e-1); room = Set{R}(g.code[q][3] for q in pack:e-1)
        pack < e || continue                 # nothing to pack: it runs on all lanes
        out = Set{R}(a[2] for a in g.code[p+1:pack-1] if a[1] == "SCAT")
        for q in p+1:pack-1, (k, a) in enumerate(g.code[q])
            col(a) && !(k == 4 && g.code[q][1] == "SCAT" && a === i[6]) || continue      # its own list of lanes isn't one of the packed columns
            first_[a] <= p && !(a in packed) && !(a in out) && return "a branch reads a column that it doesn't pack: $(a.cls)$(a.id) at $(q - 1)"
            first_[a] > p && last_[a] >= e && !(a in out) && return "a column made in a branch is read after it: $(a.cls)$(a.id) at $(q - 1)"
        end
    end
    nothing
end

function encode(g::G, outs::Vector{R}, names)
    w = packs!(g); w === nothing || Gen.giveup(w)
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
    # A result that nobody reads again may change places with its target instead of being copied.
    for (p, i) in enumerate(g.code); i[1] == "SCAT" && i[3].cls === :v && last_[i[3]] == p && (i[5] = i[5] | 2); end
    n = length(g.code); code = zeros(UInt32, 8, n); text = String[]
    back = Dict(v => k for (k, v) in names)
    for (p, i) in enumerate(g.code)
        code[1, p] = i[1] isa Int ? i[1] : names[i[1]]
        for (k, a) in enumerate(i[2:end])
            code[k+1, p] = a isa R ? at[a] : a isa Label ? a.at - 1 : a isa String ? names[a] : a isa Integer ? a % UInt32 : error("operand $a")
        end
        push!(text, string(p - 1, ": ", i[1] isa Int ? family(names, i[1]) : i[1], " ", join([a isa R ? "$(a.cls)$(at[a])" : a isa Label ? "->$(a.at-1)" : string(a) for a in i[2:end]], " ")))
    end
    # The columns and bits that the body of a recursion uses: each frame has its own.
    for (p, i) in enumerate(g.code)
        i[1] == "REC" || continue; body, ret, e = i[3].at, i[4].at, i[2].at; mine = Dict{Int,Bool}()
        for q in p+2:e-1, (k, a) in enumerate(g.code[q])
            a isa R && a.cls !== :s && (q >= body && q < ret || k == (q < body ? 2 : 3)) || continue
            mine[at[a]] = a.cls === :b; a.cls === :ids && (mine[at[a]+1] = false)
        end
        size(code, 2) == n && (code = hcat(code, UInt32[names["HALT"]; zeros(UInt32, 7)]))
        code[2, p+1] = size(code, 2); code[3, p+1] = length(mine)
        for (r, b) in sort(collect(mine)); code = hcat(code, UInt32[names["RL"], r, b, 0, 0, 0, 0, 0]); end
    end
    n = size(code, 2)
    Program(vec(code), n, ns, nb, nv, UInt64[c[1] for c in consts], first_input, Any[k for (k, _) in inputs], UInt32[at[r] for r in outs], copy(g.sites), text, cost(g, names))
end
family(names, op) = (best = ("", -1); for (k, v) in names; startswith(k, "v_") && v <= op && v > best[2] && (best = (k, v)); end; "$(best[1])+$(op - best[2])")

# Nanoseconds on the M2: an instruction's dispatch, and its work for each lane, as `opcost.jl` measured them. One rule for all loops.
const LANE = Dict("LDC" => 0.1, "LDG" => 0.5, "STC" => 0.2, "STG" => 0.8, "FOLD" => 0.9, "GFOLD" => 1.2, "VFOLD" => 0.1, "CAPV" => 0.15, "CAPS" => 0.1, "CAPB" => 0.1, "PK" => 0.1, "PKB" => 0.3, "SCAT" => 0.3, "FLUSH" => 0.02,
    "v_sqrt" => 0.31, "v_sitofh" => 0.2, "v_uitofh" => 0.2, "v_ctlz" => 0.63, "v_cttz" => 0.2, "v_sdiv" => 0.35, "v_udiv" => 0.31, "v_srem" => 0.46, "v_urem" => 0.42, "v_hmin" => 0.6, "v_hmax" => 0.6, "v_over" => 0.35,
    "v_f3" => 0.14, "v_h3" => 0.14, "v_i3" => 0.17, "v_i3r" => 0.17, "v_f4" => 0.16, "v_f22" => 0.17, "v_fma2" => 0.2, "v_sel" => 0.16, "v_sf" => 0.15, "v_si" => 0.15)
# For the table only: how much of a program's cost, by this same estimate, is work on columns.
const SHARE = Dict{Float64,Float64}()
function cost(g::G, names)
    total = 0.0; columns = 0.0; back = sort([(v, String(k)) for (k, v) in names if startswith(k, "v_")]); fam(op) = back[searchsortedlast(back, op; by=first)]
    one = get(g.consts, UInt64(1), nothing)
    for (p, i) in enumerate(g.code)
        times = 1.0; lanes = 1.0; serial = false
        for (a, b, t) in g.spans
            a < p <= b || continue
            o = g.code[a][1]
            if o == "BLOCK"; times *= ceil(t / 512); lanes = min(t, 512.0); elseif o == "SER"; serial = true; elseif o in ("ARM", "UIF"); times *= t; else times *= t; end
        end
        op = i[1]
        c = if serial; 1.3 * lanes
        elseif op isa Int
            (k, f) = fam(op); 3 + lanes * (f in ("v_f2", "v_h2") && op - k >= 12 ? 0.17 : f == "v_i2" && 6 <= op - k <= 8 ? 0.21 : get(LANE, f, 0.125))
        elseif op == "LDC"; 4 + lanes * (i[5] == one ? (i[6] >> 16 == 8 ? 0.08 : 0.2) : 0.5)
        elseif op == "STC"; 4 + lanes * (i[5] == one ? 0.15 : 0.5)
        elseif haskey(LANE, op); 4 + lanes * LANE[op]
        elseif op == "BLOCK" || op == "VLOOP"; 40.0
        elseif op == "SER"; 2.0 * lanes
        elseif op == "ARM"; 15.0
        elseif op == "REC" || op == "CALLS"; 200.0
        elseif op in ("PARG", "PASS", "RESV", "PRET"); 4 + 0.5 * lanes
        else 1.5; end
        total += times * c; !serial && (op isa Int || op != "FOLD" && op != "GFOLD" && haskey(LANE, op) || op in ("LDC", "STC")) && (columns += times * c)
    end
    SHARE[total] = columns / total
    total
end
end
