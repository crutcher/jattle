# An anonymous function called with arguments its one method doesn't take (#1661): rc1's MethodError
# writes its type, `(::var"#1#2")`, names it `#1`, an anonymous function, and lists its method.
f = x -> x + 1
println(f(1))
f(1, 2)
