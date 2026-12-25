# An inner constructor, a method in a struct's body that calls `new` (#1700).
# Lifted by: #1700
println(1)
struct Even
    n::Int
    Even(n) = new(2n)
end
println(Even(3).n)
