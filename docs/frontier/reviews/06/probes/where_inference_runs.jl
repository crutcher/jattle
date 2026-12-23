# Where inference runs (RFC 06, Evidence and Proposal 3). A consultation folded into a compiled caller and
# one made at run time can give different answers, even in the default mode. Run under the default mode,
# -O1, -O0 and --compile=min, and under 1.12.6: expected/where_inference_runs.txt.
show1(label, x) = println(rpad(label, 44), x)

# The RFC's example, and held-out cases W-0195, W-0387, W-0866 and W-0990.
show1("top level: promote_op(x -> typeof(true))", Base.promote_op(x -> typeof(true), Int64))
f() = Base.promote_op(x -> typeof(true), Int64)
show1("in a function: the same", f())

# promote_op(typeof, T): the argument is a type, so even a compiled caller sees Type{T}.
show1("top level: promote_op(typeof, Int)", Base.promote_op(typeof, Int))
g(S) = Base.promote_op(typeof, S)
show1("in a function: promote_op(typeof, S)", g(Int))

# Broadcast folds _return_type inside its own compiled copy, so the top level prints DataType[].
show1("top level: typeof.(Int[])", typeof.(Int[]))
show1("through invokelatest: typeof.(Int[])", Base.invokelatest(() -> typeof.(Int[])))
