# Compares the walker's line tables with the lines that Julia's own lowering records.
#   walk --lines FILE... > TABLE; julia docs/frontier/rfc02/walk/lines_against_julia.jl TABLE
# For each top-level statement: every line the walker stops at should be a line that Julia has a statement for, and
# every line Julia has a statement for should be one the walker stops at (or inside a statement that takes several lines).
function lines!(out, ci::Core.CodeInfo)
    for pc in 1:length(ci.code)
        l = Base.Compiler.getdebugidx(ci.debuginfo, pc)[1]
        l > 0 && push!(out, Int(l))
    end
    foreach(x -> inside!(out, x), ci.code)
end
inside!(out, x::Core.CodeInfo) = lines!(out, x)
inside!(out, x::Expr) = foreach(a -> inside!(out, a), x.args)
inside!(out, x) = nothing

function statements(file)
    out = Any[]
    top = Meta.parseall(read(file, String); filename = file)
    line = LineNumberNode(1, Symbol(file))
    for a in top.args
        a isa LineNumberNode && (line = a; continue)
        # A line with `;` is one of Julia's statements and several of the walker's.
        for x in (Meta.isexpr(a, :toplevel) ? a.args : Any[a])
            x isa LineNumberNode ? (line = x) : push!(out, (line, x))
        end
    end
    out
end

function main(table)
    files = Dict{String,Vector{Tuple{Int,Vector{Int}}}}()
    for l in eachline(table)
        f, i, ls = split(l, '\t')
        push!(get!(files, f, []), (parse(Int, i), isempty(ls) ? Int[] : parse.(Int, split(ls, ','))))
    end
    n = extra = missed = bad = structs = 0
    for (f, rows) in sort(collect(files); by = first)
        stmts = statements(f)
        # A run that threw has only the statements that it began.
        length(stmts) >= length(rows) || (bad += 1; continue)
        m = Module()
        for ((line, e), (_, ours)) in zip(stmts, rows)
            low = Meta.lower(m, Expr(:block, line, e))
            julia = Set{Int}()
            low isa Expr && low.head === :thunk || continue
            inside!(julia, low)
            n += 1
            # Julia gives a struct's constructors the line of its first field. The walker gives them none.
            Meta.isexpr(e, :struct) && (structs += 1; continue)
            for l in ours
                l in julia || l == line.line || (extra += 1; extra <= 15 && println("only the walker: $f:$l"))
            end
            for l in julia
                l in ours || l == line.line || (missed += 1; missed <= 15 && println("only Julia: $f:$l"))
            end
        end
    end
    println("$n statements, $structs of them structs, which are left out, in $(length(files) - bad) files; lines only the walker has: $extra; lines only Julia has: $missed; files left out: $bad")
end
main(ARGS[1])
