# Print the already lowered methods. No definitions or examples run here.
include(joinpath(pwd(), "tools/julia/difftest/lower.jl"))
function bodies()
    for row in eachline(ARGS[1])
        id, file, lo, hi, name = split(row,'\t')
        for line in parse(Int,lo):parse(Int,hi), m in get(sites,(file,line),Method[])
            string(m.name) == name || continue
            io = IOBuffer()
            try
                println(io,"body")
                ir_code(io,Base.uncompressed_ast(m),m.module)
            catch
                continue
            end
            println(join((id, file, line, m.module, name, m.nargs-1, bytes2hex(take!(io))),'\t'))
        end
    end
end
const sites = Dict{Tuple{String,Int},Vector{Method}}()
Base.visit(Core.methodtable) do m
    push!(get!(Vector{Method},sites,(String(m.file),Int(m.line))),m)
end
bodies()
