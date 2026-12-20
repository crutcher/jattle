# Blocks, and statements joined by ;.
x = begin
    a = 2
    a * 21
end
println(x)
y = (b = 3; b + 4)
println(y); println(begin end)
z = begin end
println(z)
