# count top-level statements in Base's include closure
const B = joinpath(get(ENV, "JULIA_SRC", "../julia"), "base")  # a Julia checkout at v1.14.0-rc1
const JS = Base.JuliaSyntax
seen = String[]; stats = Dict{String,Tuple{Int,Int,Int}}()
kinds = Dict{Symbol,Int}()
function classify(ex)
    ex isa Expr || return :other
    h = ex.head
    h === :function && return :def
    h === :(=) && ex.args[1] isa Expr && ex.args[1].head in (:call,:where,:(::)) && return :def
    h in (:struct,:abstract,:primitive) && return :type
    h in (:const,) && return :const
    h === :macrocall && return Symbol("macro ", ex.args[1])
    h in (:for,:if,:while,:let,:block,:call) && return h
    return h
end
function walk(file)
    isfile(file) || return
    src = read(file, String)
    top = Meta.parseall(src; filename=file)
    n = 0; incs = String[]
    function go(ex)
        ex isa LineNumberNode && return
        if ex isa Expr && ex.head === :call && ex.args[1] === :include && ex.args[end] isa String
            push!(incs, normpath(joinpath(dirname(file), ex.args[end]))); return
        end
        if ex isa Expr && ex.head === :toplevel; foreach(go, ex.args); return; end
        if ex isa Expr && ex.head === :module; foreach(go, ex.args[end].args); return; end
        n += 1; k = classify(ex); kinds[k] = get(kinds,k,0)+1
    end
    go(top)
    push!(seen, file); stats[file] = (n, countlines(file), length(incs))
    foreach(walk, incs)
end
walk(joinpath(B,"boot.jl"))
a = (length(seen), sum(s[1] for s in values(stats)), sum(s[2] for s in values(stats)))
println("boot: files,stmts,lines=", a)
walk(joinpath(B,"Base_compiler.jl"))
b = (length(seen), sum(s[1] for s in values(stats)), sum(s[2] for s in values(stats)))
println("boot+Base_compiler closure: ", b)
walk(joinpath(B,"Base.jl"))
println("all: ", (length(seen), sum(s[1] for s in values(stats)), sum(s[2] for s in values(stats))))
for (k,v) in sort(collect(kinds), by=last, rev=true)[1:30]; println(k, " ", v); end
