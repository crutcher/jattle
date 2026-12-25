# The lowered half of the rescan: every method in the 1.14.0-rc1 system image whose module is Base or
# under it (or Core), scanned for :foreigncall, as #103 did on 1.13.5. Catches names built by @eval.
# Usage: julia +1.14.0-rc1 lowered.jl <static.tsv> <out.tsv>
static, out = ARGS
under(m::Module) = m === Base || m === Core || (parentmodule(m) !== m && under(parentmodule(m)))
syms = Dict{String, Int}()
where_ = Dict{String, String}()   # symbol => top module under Base or Core where first seen
cur = Ref("")
nmeth = Ref(0)
function sym_of(x)
    x isa QuoteNode && return string(x.value)
    x isa Symbol && return string(x)
    x isa String && return x
    x isa Tuple && return sym_of(x[1])
    x isa Expr && x.head === :tuple && return sym_of(x.args[1])                          # (:f, lib)
    x isa Expr && x.head === :call && length(x.args) >= 2 && return sym_of(x.args[2])   # tuple(:f, lib)
    return nothing
end
scan(ex) = nothing
function scan(ex::Expr)
    if ex.head === :foreigncall
        s = sym_of(ex.args[1])
        s === nothing || (syms[s] = get(syms, s, 0) + 1; get!(where_, s, cur[]))
    end
    foreach(scan, ex.args)
end
Base.visit(Core.methodtable) do m
    m isa Method && under(m.module) || return
    nmeth[] += 1
    top = m.module; while parentmodule(top) ∉ (Base, Core, top); top = parentmodule(top); end
    cur[] = m.module === Base ? "Base" : string(top)
    ci = try Base.uncompressed_ir(m) catch; return end
    ci isa Core.CodeInfo && foreach(scan, ci.code)
end
st = Set(first.(split.(readlines(static)[2:end], '\t')))
lo = Set(keys(syms))
fam(s) = startswith(s, "mpfr_") ? "MPFR" : startswith(s, "__gmp") ? "GMP" : startswith(s, "jl_") ? "jl_*" : "other"
println("methods scanned: ", nmeth[], "; distinct lowered symbols: ", length(lo))
both = union(st, lo)
println("static ∪ lowered: ", length(both), "; only lowered: ", length(setdiff(lo, st)), "; only static: ", length(setdiff(st, lo)))
for f in ("GMP", "MPFR", "jl_*", "other")
    println("  only lowered, ", rpad(f, 6), count(s -> fam(s) == f, setdiff(lo, st)))
end
open(out, "w") do io
    for s in sort!(collect(setdiff(lo, st))); println(io, s, '\t', fam(s), '\t', syms[s], '\t', where_[s]); end
end
bymod = Dict{String, Int}()
for s in setdiff(lo, st); bymod[where_[s]] = get(bymod, where_[s], 0) + 1; end
println("only lowered, by module: ", sort!(collect(bymod); by = last, rev = true))
inbase = Set(s for s in lo if !(startswith(where_[s], "Compiler") || startswith(where_[s], "Core.Compiler") || startswith(where_[s], "Base.JuliaSyntax") || startswith(where_[s], "Base.Compiler")))
println("lowered, outside Compiler and JuliaSyntax: ", length(inbase), "; with static: ", length(union(st, inbase)))
