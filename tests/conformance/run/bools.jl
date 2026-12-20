# Bool's own arithmetic: two Bools give a Bool for *, &, |, xor, div; + and - give Int64.
println(true + true, true - false, -true, +false)
println(true * false, true & true, false | true, true ⊻ true)
println(div(true, true), rem(true, true), !true, ~false)
println(true + 1, true * 3)
