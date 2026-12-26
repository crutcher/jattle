# A closure held by a constant global of its own name (#1661): rc1 prints it by that global's name, `h`,
# its type as `typeof(h)`, and `show` writes `Main.h`. verne runs `const` (#1867), but its type prints by
# its own name until printing can read Main's bindings (#2372): a known difference until then.
println(1)
const h = let
  h(x) = x
  h
end
println(h)
println(typeof(h))
show(h)
println()
