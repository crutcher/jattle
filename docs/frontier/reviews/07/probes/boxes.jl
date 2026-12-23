# Whether Julia boxes a captured variable shows in values (Verne's #936, #937) and in inferred element types.
function f936()
    local x
    fs = []
    for i in 1:3
        x = i
        push!(fs, () -> x)
    end
    [g() for g in fs]
end
println("#936, closures over one x: ", f936())
function e936()
    local x
    out = []
    for i in 1:2
        x = i
        push!(out, typeof([y + x for y in Int[]]))
    end
    out
end
println("#936's shape, element types: ", e936())
function once(); x = 1; typeof([y + x for y in Int[]]); end
println("assigned once: ", once())
function after(); x = 1; t = typeof([y + x for y in Int[]]); x = 2; t; end
println("assigned again after the capture: ", after())
function branch(b); if b; x = 1; else; x = 2; end; typeof([y + x for y in Int[]]); end
println("assigned in both branches: ", branch(true))
