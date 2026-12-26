# A struct's instance passed where a function is expected and called there (#1661), the mistake rc1's
# second line warns of.
struct Tag end
function apply(g, v)
  g(v)
end
println(apply(x -> x * 3, 2))
apply(Tag(), 1)
