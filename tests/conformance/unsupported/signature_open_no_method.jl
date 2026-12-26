# A `MethodError` with a method over open types in the table (#1236): rc1's closest candidates list
# `g(!Matched::Type{>:Int64})`, but Verne's leave an open signature out, so the error is refused, caught
# or not.
# Lifted by: #2537
println(0)
g(::Type{>:Int}) = 7
try
    g(1)
catch e
    println(e isa MethodError)
end
