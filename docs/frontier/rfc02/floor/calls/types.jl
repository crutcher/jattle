# Run in a fresh rc1 process. Never display an unfinished DataType.
function answer(call, name, expr)
    value = try
        call()
    catch err
        return println(name, '\t', expr, '\t', replace(sprint(showerror, err), "\n" => "\\n"))
    end
    println(name, '\t', expr, '\t', replace(repr(value), "\n" => "\\n"))
end
macro sample(name, expr)
    :(answer(() -> $(esc(expr)), $(string(name)), $(string(expr))))
end

using Core: svec
function finish(t, fields...)
    Core._setsuper!(t, Any)
    Core._typebody!(t, fields...)
end

@sample _abstracttype finish(Core._abstracttype(Main, :Root, svec()))
@sample _abstracttype typeof(finish(Core._abstracttype(Main, :Family, svec(TypeVar(:T)))))
@sample _abstracttype Core._abstracttype(Main, "Root", svec())

@sample _primitivetype sizeof(finish(Core._primitivetype(Main, :Flag, svec(), 1)))
@sample _primitivetype sizeof(finish(Core._primitivetype(Main, :Word24, svec(), 24)))
@sample _primitivetype Core._primitivetype(Main, :Zero, svec(), 0)

@sample _structtype finish(Core._structtype(Main, :UnitBox, svec(), svec(), svec(), false, 0), svec())
@sample _structtype fieldtypes(finish(Core._structtype(Main, :Cell, svec(), svec(:x), svec(1, :const), true, 1), svec(Int)))
@sample _structtype Core._structtype(Main, :Box, svec(), svec(:x), svec(1, :const), false, 1)

const child = Core._abstracttype(Main, :Child, svec())
@sample _setsuper Core._setsuper!(child, Real)
@sample _typebody Core._typebody!(child)
@sample _setsuper Core._setsuper!(child, Any)
@sample _setsuper Core._setsuper!(Core._abstracttype(Main, :Bad, svec()), Int)

const item = Core._structtype(Main, :Item, svec(), svec(:x), svec(), false, 1)
Core._setsuper!(item, Any)
@sample _typebody Core._typebody!(item, svec(Int))
@sample _typebody Core._typebody!(item, svec(Int))

cell(t) = finish(Core._structtype(Main, :Cell, svec(), svec(:x), svec(), false, 1), svec(t))
@sample _equiv_typedef Core._equiv_typedef(Int, Int)
@sample _equiv_typedef Core._equiv_typedef(Int, UInt)
@sample _equiv_typedef Core._equiv_typedef(cell(Int), cell(Float64))

@sample _typevar Core._typevar(:T, Union{}, Real)
@sample _typevar Core._typevar(:T, Number, Int)
@sample _typevar Core._typevar(:T, Union{}, 1)

capture(x::T) where {T} = T
const m = only(methods(capture))
@sample _compute_sparams Core._compute_sparams(m, capture, 2)
@sample _compute_sparams Core._compute_sparams(m, capture, :symbol)
@sample _compute_sparams Core._compute_sparams(nothing, capture, 2)

@sample apply_type Core.apply_type(Array, Int, 1)
@sample apply_type Core.apply_type(Union, Int, Real)
@sample apply_type Core.apply_type(Tuple, Vararg{Int}, Bool)

# Core wrappers at base/boot.jl:368,398–403 perform these ccalls.
const tv = TypeVar(:T, Real)
@sample jl_type_unionall UnionAll(tv, Tuple{tv, tv})
@sample jl_type_unionall UnionAll(tv, tv)
@sample jl_type_unionall UnionAll(tv, 1)

const node = TypeVar(:Node)
info(t) = svec(svec(), svec(:next), svec(), true, 0, Any, svec(t))
resolve(t, old=nothing) = Core.resolve_typegroup(Main, svec(node), svec(info(t)), svec(old))
const earlier = only(resolve(node))
@sample jl_resolve_typegroup resolve(Int)
@sample jl_resolve_typegroup only(resolve(node, earlier)) === earlier
@sample jl_resolve_typegroup resolve(1)
