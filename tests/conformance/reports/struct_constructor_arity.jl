# A struct called with the wrong number of arguments (#740): Julia's constructor MethodError and its
# closest candidate, the default constructor.
struct Pair
    a
    b
end
println(Pair(1, (2, 3)))
Pair(1)
