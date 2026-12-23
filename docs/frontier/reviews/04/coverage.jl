# How much of the conformance programs lowering's refinement theorem reaches (RFC 04).
#
#     julia +1.14.0-rc1 docs/frontier/reviews/04/coverage.jl DIR
#
# It reads each `.jl` file in DIR (`tests/conformance/run`), takes its top-level statements as
# `lower/specs/Run.antt` does (a `toplevel` within the file's flattened), and puts each in one class:
#
#   before    before the program's first definition: run by `eval_ir`, which `lower-refines` is about
#   plain     after it, defining nothing and calling none of the program's own functions or types
#   abstract  declares an abstract type, and defines nothing else
#   fn_decl   `function f end`, and defines nothing else
#   method    defines a method or a struct (whose constructors are methods)
#   calls     defines nothing, and calls a function or type of the program's, or a global it assigned
#
# Syntactic, so approximate. A call through a global that holds a builtin counts as `calls`, so
# `plain` is, if anything, too small. A program that throws stops there; its later statements are
# counted all the same.
is_sig(x) = x isa Expr && (x.head === :call || (x.head in (:where, :(::)) && is_sig(x.args[1])))
sig_name(x) = x.head === :call ? x.args[1] : sig_name(x.args[1])
type_name(x) = x isa Expr ? type_name(x.args[1]) : x

# The definitions in a tree, as `has_def` finds them: their class, and the name each gives.
function defs!(out, x)
    x isa Expr || return out
    x.head in (:quote, :inert) && return out
    if x.head === :function
        push!(out, length(x.args) == 1 ? (:fn_decl, x.args[1]) : (:method, sig_name(x.args[1])))
    elseif x.head === :(=) && is_sig(x.args[1])
        push!(out, (:method, sig_name(x.args[1])))
    elseif x.head === :abstract
        push!(out, (:abstract, type_name(x.args[1])))
    elseif x.head === :struct
        push!(out, (:method, type_name(x.args[2])))
    else
        foreach(a -> defs!(out, a), x.args)
    end
    out
end

function calls_any(x, own)
    x isa Expr || return false
    x.head in (:quote, :inert) && return false
    if x.head === :call
        f = x.args[1]
        (f isa Symbol ? f in own : true) && return true
    end
    any(a -> calls_any(a, own), x.args)
end

function assigned!(own, x)
    x isa Expr || return own
    if x.head === :(=) && x.args[1] isa Symbol
        push!(own, x.args[1])
    end
    foreach(a -> assigned!(own, a), x.args)
    own
end

flat(x) = x isa Expr && x.head === :toplevel ? reduce(vcat, map(flat, x.args); init = Any[]) : x isa LineNumberNode ? Any[] : Any[x]

function classes(text, name)
    own, started, out = Set{Any}(), false, Symbol[]
    for s in flat(Meta.parseall(text; filename = name))
        ds = defs!(Tuple{Symbol,Any}[], s)
        started |= !isempty(ds)
        kind = !started ? :before :
            any(d -> d[1] === :method, ds) ? :method :
            any(d -> d[1] === :fn_decl, ds) ? :fn_decl :
            !isempty(ds) ? :abstract : calls_any(s, own) ? :calls : :plain
        push!(out, kind)
        foreach(d -> push!(own, d[2]), ds)
        isempty(ds) && assigned!(own, s)
    end
    out
end

const ORDER = (:before, :plain, :abstract, :fn_decl, :method, :calls)
function main(dir)
    files = sort(filter(endswith(".jl"), readdir(dir)))
    of = Dict(f => classes(read(joinpath(dir, f), String), f) for f in files)
    n = sum(length, values(of))
    println(length(files), " programs, ", n, " top-level statements")
    for k in ORDER
        c = sum(count(==(k), v) for v in values(of))
        println("  ", rpad(k, 9), lpad(c, 5), "  ", round(100c / n; digits = 1), "%")
    end
    whole(ks) = count(f -> all(in(ks), of[f]), files)
    println("programs that define nothing:                      ", whole((:before,)))
    println("programs whole with the bridge (plain, too):       ", whole((:before, :plain)))
    println("  and with abstract types and function f end:      ", whole((:before, :plain, :abstract, :fn_decl)))
    println("  and with methods, structs and calls (item 8):    ", whole(ORDER))
end
main(ARGS[1])
