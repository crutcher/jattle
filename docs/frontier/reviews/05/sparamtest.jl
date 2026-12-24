# RFC 05, item 4: the static parameters that rc1's methods see, against the model's environment.
#   julia +1.14.0-rc1 --startup-file=no sparamtest.jl <universe> [shard/nshards]
# Each `Tuple{…} where …` of the universe (difftest.jl's) becomes a real method that returns its static
# parameters, or `nothing` for one that isn't defined (reading it throws `UndefVarError`). It is called on
# up to 12 argument lists it applies to, and each parameter is compared with `defined_value` of the
# model's `dispatch_env`. So this checks dispatch's own path (jl_type_intersection_env_s), which reads the
# search's environment and never runs the intersection half when the call is below the signature.
#   rc1 may compile a call for a wider signature (`get_compileable_sig`: `DataType` for a type argument, a
# Vararg for a long tail), and then the method sees that signature's environment (gf.c 4951-4992). So a call
# passes if rc1's values are the model's for one of the two signatures. `differ` counts the calls where the
# two environments aren't the same, and `wide` those of them where the method saw the wider one's.
#   Each call gets a method of its own: rc1 reuses what an earlier call compiled if it covers the new one,
# with the earlier call's value for a parameter that the new one doesn't determine (new-bugs.md, *history*).
#   nobounds: calls that match only by a wrong yes, nearly always because no type satisfies the declared bounds.
# They aren't made, since rc1 crashes on some of them (new-bugs.md, *crash*).
include(joinpath(@__DIR__, "envtest.jl"))

# A type as an expression: closed parts stay objects, each open variable gets its own name.
name!(names, v) = get!(() -> Symbol(v.name, :_, length(names)), names, v)
function ex(t, names)
    t isa TypeVar && return haskey(names, t) ? names[t] : error("free $t")
    t isa Union && return Base.has_free_typevars(t) ? Expr(:curly, Union, ex(t.a, names), ex(t.b, names)) : t
    t isa Core.TypeofVararg && return !isdefined(t, :T) ? Vararg : !isdefined(t, :N) ? Expr(:curly, Vararg, ex(t.T, names)) :
        Expr(:curly, Vararg, ex(t.T, names), ex(t.N, names))
    t isa Type && Base.has_free_typevars(t) || return t isa Type ? t : QuoteNode(t)
    if t isa UnionAll
        d = decl(t.var, names)
        return Expr(:where, ex(t.body, names), d)
    end
    t isa Core.TypeEq && return Expr(:curly, Type, ex(getfield(t, :T), names))
    t isa Core.TypeEgal && return Expr(:curly, Core.TypeEgal, ex(getfield(t, :T), names))
    Expr(:curly, t.name.wrapper, (ex(p, names) for p in t.parameters)...)
end
function decl(v, names)
    lb, ub = v.lb === Union{} ? nothing : ex(v.lb, names), v.ub === Any ? nothing : ex(v.ub, names)
    s = name!(names, v)
    lb === nothing && return ub === nothing ? s : Expr(:<:, s, ub)
    Expr(:comparison, lb, :<:, s, :<:, ub === nothing ? Any : ub)
end
const METHODS = Ref(0)
function method_of(t, i)
    names = IdDict{TypeVar,Symbol}()
    vars, decls = TypeVar[], Any[]
    while t isa UnionAll
        push!(decls, decl(t.var, names)); push!(vars, t.var)
        t = t.body
    end
    f = Symbol(:sp_, i, :_, METHODS[] += 1)
    args = [Expr(:(::), Symbol(:x, k), ex(p, names)) for (k, p) in enumerate(t.parameters)]
    results = [:(try Some{Any}($(names[v])) catch err; err isa UndefVarError ? nothing : rethrow() end) for v in vars]
    Core.eval(Main, Expr(:function, Expr(:where, Expr(:call, f, args...), decls...), Expr(:block, Expr(:tuple, results...))))
    g = Base.invokelatest(getfield, Main, f)
    g, only(methods(g))
end

const PARAMS = Any[Int, String, Float64, Real, Integer, Number, Any, Union{Int,String}, Union{Int,Float64}, Ref, Ref{Int}, Ref{Ref},
                   Ref{Union{Int,String}}, Ref{T} where T<:Integer, Tuple{Int,Int}, P2, P2{Int,String}, Union{}, Vector, DataType]
const VALUES = Any[1, 2, "a", 1.0, 'c', true, nothing, 0x01, (), (1,), (1, 1), (1, "a"), ("a", 1), (1.0, 2), ((1,), 1), (1, 1, 1), (1, 1, "a"),
                   Val(1), Val(2), Val(:a), Val(Int), Any[1], [1], [1.0], Real[1], Union{Int,String}[1], [[1]], Ref(Ref(1)),
                   (Base.RefValue{p}() for p in PARAMS)..., (P2{p,q}() for p in PARAMS[1:9] for q in PARAMS[1:3:12])...]
const TYPES = Any[PARAMS; Any[Union{Nothing,Vector}, Union{Int,Nothing}, Type, Type{Int}, Tuple, Tuple{T,T} where T, Array, Array{Int},
                              Vector{Int}, Vector{T} where T<:Integer, Matrix, Union, UnionAll, Core.TypeofBottom, Bool]]
const POOL = Any[VALUES; TYPES]
key(v) = v isa Type ? Core.TypeEgal{v} : typeof(v)

function calls(sig, rng, want)
    ps = Any[Base.unwrap_unionall(sig).parameters...][2:end]
    fits(p) = (q = Base.rewrap_unionall(Tuple{p}, sig); Any[v for v in POOL if Tuple{key(v)} <: q])
    va = !isempty(ps) && Base.isvarargtype(ps[end])
    fixed = [fits(p) for p in (va ? ps[1:end-1] : ps)]
    tail = va ? fits(Base.unwrapva(ps[end])) : Any[]
    any(isempty, fixed) && return Any[]
    found = Any[]
    for _ in 1:150
        length(found) >= want && break
        n = !va || isempty(tail) ? 0 : rand(rng, 0:3)
        same = n > 0 && rand(rng) < 0.6 ? fill(rand(rng, tail), n) : Any[rand(rng, tail) for _ in 1:n]
        args = Any[(rand(rng, f) for f in fixed)...; same...]
        # repeated positions: often the same argument, which the diagonal rule wants
        length(args) >= 2 && rand(rng) < 0.5 && (args[2] = args[1])
        k = Tuple{map(key, args)...}
        any(a -> a[2] === k, found) && continue
        Tuple{Base.unwrap_unionall(sig).parameters[1],k.parameters...} <: sig && push!(found, (args, k))
    end
    found
end

function rightly(x, y)          # does the spec that RFC 05 proposes find the call below the signature too?
    foreach(k -> FEATURES[k] = false, PROPOSED)
    r = try verdict(x, y; budget = 100_000) catch err; err isa Unsupported ? :refused : rethrow() end
    foreach(k -> FEATURES[k] = true, PROPOSED)
    r === :yes
end

function main_sparams()
    which = ARGS[1]
    k, n = length(ARGS) > 1 ? parse.(Int, split(ARGS[2], '/')) : (1, 1)
    U = [t for t in universe(which) if t isa UnionAll && Base.unwrap_unionall(t) isa DataType && Base.unwrap_unionall(t).name === Tuple.name]
    nm = nc = ns = nu = bad = nskip = nobounds = differ = wide = 0
    out = String[]
    for i in k:n:length(U)
        local f, m
        try f, m = method_of(U[i], i) catch; nskip += 1; continue end
        rng = Xoshiro(i)
        nm += 1
        for (args, _) in calls(m.sig, rng, 12)
            f, m = method_of(U[i], i)
            atype = Tuple{typeof(f),map(key, args)...}
            rightly(atype, m.sig) || (nobounds += 1; continue)
            got = try Base.invokelatest(f, args...) catch err; err end
            if !(got isa Tuple)
                nskip += 1
                length(out) < 8 && push!(out, "CALL $(m.sig) on $(map(key, args)): $(typeof(got))")
                continue
            end
            _, env = dispatch_env(atype, m.sig)
            csig = Base.Compiler.get_compileable_sig(m, atype, Core.svec(env...))
            wenv = csig === nothing || csig === atype ? env : dispatch_env(csig, m.sig)[2]
            nc += 1
            ns += length(got)
            nu += count(isnothing, got)
            agrees(e) = all(((g, s),) -> (w = defined_value(s); (g === nothing) == (w === nothing) && (g === nothing || something(g) === something(w))), zip(got, e))
            ok = agrees(env) || agrees(wenv)
            if any(((p, q),) -> (a = defined_value(p); b = defined_value(q); (a === nothing) != (b === nothing) || a !== nothing && something(a) !== something(b)), zip(env, wenv))
                differ += 1
                agrees(env) || (wide += 1)
            end
            if !ok
                bad += 1
                length(out) < 8 && push!(out, "SPARAM $(m.sig)\n      on $(map(key, args))\n      julia=$got\n      model=$(showenv(env))")
            end
        end
    end
    println("RESULT ", which, " methods ", nm, " calls ", nc, " sparams ", ns, " undefined ", nu, " bad ", bad, " differ ", differ, " wide ", wide, " nobounds ", nobounds, " skipped ", nskip)
    foreach(s -> println("  ", s), out)
end
main_sparams()
