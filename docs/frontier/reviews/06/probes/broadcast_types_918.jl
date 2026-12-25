# #918's method (branch verne/broadcast-type-eltype, `d97a1b337f`), evaluated into a running rc1: load it with
# -L before broadcast_types.jl to see what a build with the fix answers.
Core.eval(Base.Broadcast, :(_bc_eltype(x::Ref{Type{T}}, i) where {T} = _broadcast_getindex(x, i)))
