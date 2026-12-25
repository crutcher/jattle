# A `do` block: a closure passed as the first argument (#1660).
# Lifted by: #1660
println(1)
apply_to(f, x) = f(x)
y = apply_to(2) do v
    v * 10
end
println(y)
