# Macros with a method for the 1.14 edition, whose first argument is a `MacroContext` and whose arguments and
# result are `Syntax`, in every loaded module of a plain 1.14.0-rc1. `expand_macro` tries that method first,
# whatever the caller's edition (JuliaLowering/src/macro_expansion.jl:240-252).
#   julia +1.14.0-rc1 --startup-file=no new_macros.jl
const MC = Base.JuliaLowering.MacroContext
rows = Tuple{String,String,Int}[]; old = 0
Base.visit(Core.methodtable) do m
    n = string(m.name)
    if startswith(n, "@")
        p = Base.unwrap_unionall(m.sig).parameters
        length(p) >= 2 && p[2] === MC ? push!(rows, (string(parentmodule(p[1].instance), ".", n), basename(string(m.file)), m.line)) :
            (global old += 1)
    end
    true
end
println(length(rows), " methods of ", length(unique(first.(rows))), " macros take a MacroContext; ", old, " macro methods don't")
for r in sort!(rows); println("  ", r[1], "  ", r[2], ":", r[3]); end
