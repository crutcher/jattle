# A function with no methods: a call is a `MethodError` (#656).
function g end
println(g(1))
