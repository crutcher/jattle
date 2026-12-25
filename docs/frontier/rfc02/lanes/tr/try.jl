include("top.jl")
include(ARGS[1])
const M = Plain
for (n, T) in [("dot", (Vector{Float64},Vector{Float64})), ("mandel!", (Vector{Int},Vector{Float64})), ("branch!", (Vector{Float64},Vector{Float64})), ("stencil!", (Vector{Float64},Vector{Float64})), ("gauss!", (Vector{Float64},Vector{Float64}))]
    length(ARGS) > 1 && !(n in ARGS[2:end]) && continue
    println("==== ", n)
    for p in Top.pieces(code_typed(getfield(M, Symbol(n)), T)[1][1])
        p.why == "" ? Top.show_unit(stdout, p.unit) : println("given up: ", p.why)
    end
end
