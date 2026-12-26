# A closure held by a constant global of its own name (#1661): rc1 prints it by that global's name, `h`,
# its type as `typeof(h)`, and `show` writes `Main.h`. verne runs `const` (#1867, layer 1) but prints the
# closure by its own name until layer 2: a known difference until then.
println(1)
const h = let
  h(x) = x
  h
end
println(h)
println(typeof(h))
show(h)
println()
