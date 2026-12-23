# The base report's counts of top-level statements and macro calls (`research/probes/base/cnt.jl`, `cnt2.jl`),
# corrected. Those two parsed with 1.13's syntax (`parseall` without `mod`), so a file with newer syntax ended early
# in an `:error` expression, and they looked for an included file only beside the including one.
#
#   JULIA_SRC=<a checkout or export at v1.14.0-rc1> julia +1.14.0-rc1 --startup-file=no base_counts.jl
#
# Slice A is `boot.jl` and `Base_compiler.jl`'s include closure.
const B = joinpath(get(ENV, "JULIA_SRC", "../julia"), "base")
const seen = String[]; const kinds = Dict{Symbol,Int}(); const calls = Dict{Symbol,Int}(); const n = Ref(0)
isinc(ex) = Meta.isexpr(ex, :call) && (ex.args[1] === :include || ex.args[1] == :(Base.include)) && ex.args[end] isa String
name(c) = c isa GlobalRef ? c.name : c isa Expr ? c.args[2].value : c      # `Core.@doc` and `@doc` are one
function kind(ex)
    ex isa Expr || return :other
    h = ex.head
    if h === :function || h === :(=) && Meta.isexpr(ex.args[1], (:call, :where, :(::))); :definition
    elseif h in (:struct, :abstract, :primitive); :type
    elseif h === :macrocall; name(ex.args[1]) === Symbol("@doc") ? :docstring : Symbol("a macro call")
    else h end
end
function walk(file)
    (isfile(file) && !(file in seen)) || return
    push!(seen, file)
    function inc(ex)
        p = normpath(joinpath(dirname(file), ex.args[end])); walk(isfile(p) ? p : normpath(joinpath(B, ex.args[end])))
    end
    function macros(ex)
        ex isa Expr || return
        ex.head in (:error, :incomplete) && error("not parsed: ", file, ": ", ex)
        ex.head === :macrocall && (k = name(ex.args[1]); calls[k] = get(calls, k, 0) + 1)
        foreach(macros, ex.args)
    end
    function nested(ex); isinc(ex) ? inc(ex) : ex isa Expr && foreach(nested, ex.args); end
    function go(ex)
        ex isa LineNumberNode && return
        isinc(ex) && return inc(ex)
        Meta.isexpr(ex, :toplevel) && return foreach(go, ex.args)
        Meta.isexpr(ex, :module) && return foreach(go, ex.args[end].args)
        Meta.isexpr(ex, :macrocall) && Meta.isexpr(ex.args[end], :module) && return go(ex.args[end])
        n[] += 1; k = kind(ex); kinds[k] = get(kinds, k, 0) + 1
        nested(ex)
    end
    top = Meta.parseall(read(file, String); filename=file, mod=Base)
    macros(top); go(top)
end
function report(name)
    println(name, ": ", length(seen), " files, ", sum(countlines, seen), " lines, ", n[], " statements")
    println("  kinds: ", join((string(k, " ", v) for (k, v) in sort!(collect(kinds); by=x -> (-x[2], string(x[1])))), ", "))
    println("  macro calls: ", sum(values(calls)), " of ", length(calls), " names")
end
walk(joinpath(B, "boot.jl")); walk(joinpath(B, "Base_compiler.jl")); report("slice A")
doc(k) = k in Symbol.(("@doc", "@__doc__"))
meta(k) = occursin(r"_meta$", string(k)) || k in Symbol.(("@nospecialize", "@specialize", "@nospecializeinfer", "@inline", "@noinline",
    "@propagate_inbounds", "@constprop", "@assume_effects", "@latestworld", "@pure"))
bounds(k) = k in Symbol.(("@inbounds", "@boundscheck", "@_boundscheck", "@_safeindex"))
gc(k) = k in Symbol.(("@_gc_preserve_begin", "@_gc_preserve_end", "@preserve"))
let left = sort!([(string(k), v) for (k, v) in calls if !(doc(k) || meta(k) || bounds(k) || gc(k))]; by=x -> (-x[2], x[1]))
    for (what, f) in (("docstrings", doc), ("metadata", meta), ("bounds checks", bounds), ("GC preserves", gc))
        println("    ", what, " ", sum((v for (k, v) in calls if f(k)); init=0), ": ",
                join((string(k, " ", v) for (k, v) in sort!(filter(x -> f(x[1]), collect(calls)); by=x -> (-x[2], string(x[1])))), ", "))
    end
    println("    the rest ", sum(last, left), ": ", join((string(k, " ", v) for (k, v) in left), ", "))
end
walk(joinpath(B, "Base.jl")); report("with Base.jl's closure")
