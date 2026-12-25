# The same `try`, compiled: `d` is inferred not to throw, so the optimizer drops the handler.
d(n) = n == 0 ? 0 : d(n - 1) + 1
t(n) = try; d(n); catch; -1; end
println(count(x -> x isa Core.EnterNode, code_lowered(t, (Int,))[1].code), " handler lowered, ",
        count(x -> x isa Core.EnterNode, code_typed(t, (Int,))[1][1].code), " compiled")
println(t(400_000))
println(t(10_000_000))
