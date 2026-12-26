# Pre-lower a single method definition as in definition/tools/programs/many_define.jl.
# This keeps parsing out of the experiment. No earlier method is overwritten.
value(x) = 1
macro add_method()
    lowered = Meta.lower(__module__, :(value(x::Int) = 2))
    @assert lowered.head === :thunk
    :(ccall(:jl_eval_thunk, Any, (Any, Any, Cint), $__module__, $(QuoteNode(only(lowered.args))), 1))
end
function world()
    t = Task(() -> (value(0), Base.invokelatest(value, 0)))
    @add_method
    Base.invokelatest(schedule, t)
    fetch(t)
end
