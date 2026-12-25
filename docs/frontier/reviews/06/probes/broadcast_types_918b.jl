# #918's second change (branch verne/type-element-join, `f4f66ab171`), evaluated into a running rc1: load it
# after broadcast_types_918.jl. `promote_typejoin_union` gives an upper bound for an array of types. The two
# functions are Julia's (base/promotion.jl, MIT licence), as the branch has them.
Core.eval(Base, quote
function promote_typejoin_union(::Type{T}) where T
    if T === Union{}
        return Union{}
    elseif T isa UnionAll
        return T <: Type ? Type : Any # TODO: compute more precise bounds
    elseif T isa Union
        return promote_typejoin(promote_typejoin_union(T.a), promote_typejoin_union(T.b))
    elseif T isa DataType
        T <: Tuple && return typejoin_union_tuple(T)
        return T
    elseif isTypeEgal(T)
        return typeof(type_parameter(T))
    elseif isTypeEq(T)
        return Type # a type `==` to the parameter can be of another kind
    else
        error("unreachable") # not a type??
    end
end
function typejoin_union_tuple(T::DataType)
    @_foldable_meta
    p = T.parameters::Core.SimpleVector
    lr = length(p)
    if lr == 0
        return Tuple{}
    end
    c = Vector{Any}(undef, lr)
    for i = 1:lr
        pi = p[i]
        U = unwrapva(pi)
        if U === Union{}
            ci = Union{}
        elseif U isa Union
            ci = typejoin(U.a, U.b)
        elseif U isa UnionAll && !(U <: Type)
            return Any # TODO: compute more precise bounds
        else
            ci = promote_typejoin_union(U)
        end
        if i == lr && isvarargtype(pi)
            c[i] = isdefined(pi, :N) ? Vararg{ci, pi.N} : Vararg{ci}
        else
            c[i] = ci
        end
    end
    return Base.rewrap_unionall(Tuple{c...}, T)
end
end)
