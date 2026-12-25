# A closure that captures a variable of its enclosing function (#1578's layer 4, #1658).
# Lifted by: #1658
println(1)
k = 3
function adder(n)
    x -> x + n
end
println(adder(k)(2))
