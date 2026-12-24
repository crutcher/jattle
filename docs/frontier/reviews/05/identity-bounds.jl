# `<:` can depend on which of two equal objects a variable's bounds hold, with bounds that are consistent
# (RFC 05). Any Julia from 1.10:
#   julia --startup-file=no identity-bounds.jl
# `W` below has one possible value, `Union{Int,String}`, so `A` and `B` are the same type (`A == B`). Its two
# bounds are written separately, so they are equal but not one object.
A = Ref{Ref{Ref{W}} where Union{Int,String}<:W<:Union{Int,String}}
B = Ref{Ref{Ref{Union{Int,String}}}}
Y = Ref{Ref{S}} where S
f(::Ref{Ref{S}}) where S = "f(::Ref{Ref{S}})"
f(::Any) = "f(::Any)"
println(rpad(VERSION, 22), " A == B: ", A == B, ", B <: Y: ", B <: Y, ", A <: Y: ", A <: Y,
        " (should be true), f(A) calls ", f(Base.RefValue{A.parameters[1]}()))
