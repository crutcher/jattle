# A closure held by a constant global of its own name (#1661): rc1 prints it by that global's name, `h`,
# its type as `typeof(h)`, and `show` writes `Main.h`. verne refuses `const`, so it refuses this too.
# Lifted by: #1867
println(1)
const h = let
  h(x) = x
  h
end
println(h)
println(typeof(h))
show(h)
println()
