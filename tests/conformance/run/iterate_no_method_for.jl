# A `for` over a value whose type has no `iterate` is a `MethodError` (#2057): a struct is no number,
# which alone iterates as itself.
struct N end
println(1)
for x in N()
    println(x)
end
