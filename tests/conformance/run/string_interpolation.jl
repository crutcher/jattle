# Interpolation is `Base.string` over its parts (#744): what `print` writes of each.
x = 1
println("x = $x")
println("v=$x, $(x + 1) $('c') $("in") $(1.5) $(nothing) $((1, "q")) $(:s) $(true)")
println("$("")" === "", " ", "a$(x)b" == "a1b")
struct P; a; end
println("$(P(1)) $(P("w"))")
# A `string` of Main's doesn't capture it.
string(y::Int) = "mine"
println("$(2)", " ", string(3))
f(y) = "<$y>"
println(f(2), f('c'), f("s"))
let n = 3
    println("n=$n")
end
