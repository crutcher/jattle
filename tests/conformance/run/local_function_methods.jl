# A local function of several methods (#1732): one closure type, named once as rc1 names it (`#f#f##0`),
# its value the same closure after each definition; a closure in a later method's body is named after
# `f` (`#f##1#f##2`), and the closures around it from Main's counter.
let
  g = y -> y
  f(x) = 1
  h = z -> z
  f(x, y) = (w -> w + 1)(x + y)
  k = q -> q
  println(typeof(g), " ", typeof(f), " ", typeof(h), " ", typeof(k))
  println(f(1), " ", f(1, 2))
  println(f)
end
function outer(n)
  m(x) = x
  m(x, y) = x - y
  m(n) + m(n, 1)
end
println(outer(5))
