# Calls of one method: 242,785 of them.
fib(n) = n < 2 ? n : fib(n - 1) + fib(n - 2)
println(fib(25))
