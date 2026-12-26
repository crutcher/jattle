# From the repository root, run with Julia 1.14.0-rc1 -O1 --startup-file=no --threads=1.
# stdout is counts.tsv. Count source signatures, before table and world filters.
module Census
function snapshot()
    ms = Method[]
    Base.visit(Core.methodtable) do m
        m.module === @__MODULE__() || push!(ms, m)
    end
    ms
end
end

const rows = Census.snapshot()   # before adding the probe and Toy
include(joinpath(@__DIR__, "../definition/tools/toy.jl"))

# Mirror the original dispatch.ts split. Check the extra shape assumptions used here.
simple(t) = t isa DataType && isempty(t.parameters)
function partition(ms)
    broad = Method[]
    buckets = IdDict{Any,Vector{Method}}()
    for m in ms
        sig = Base.unwrap_unionall(m.sig)
        @assert sig isa DataType && sig.name === Tuple.name && !isempty(sig.parameters)
        f = sig.parameters[1]
        if simple(f) && !isabstracttype(f)
            @assert f.name.wrapper === f
            push!(get!(buckets, f, Method[]), m)
        else
            push!(broad, m)
        end
    end
    buckets, broad
end

# Match the four TypeEq shapes.
function type_head(t)
    t isa Core.TypeEq || return false
    x = t.T
    x isa DataType || x isa TypeVar || x isa UnionAll || x === Union{}
end

# Fresh with respect to the binders already in scope. Export.tyvar assigns a
# unique start ref by identity. At the first slot all those binders are unknown.
function stage(m, f)
    s = m.sig
    used = Base.IdSet{TypeVar}()
    while s isa UnionAll
        push!(used, s.var)
        s = s.body
    end
    t = s.parameters[1]
    depth = 0
    while t isa UnionAll
        t.var in used && return 5, depth
        push!(used, t.var)
        t = t.body
        depth += 1
    end
    # 60 units of patience include the Tuple, each inner where, the
    # comparison at the leaf and a possible second comparison at Function.
    depth + 3 <= 60 || return 5, depth
    if type_head(t)
        return (depth == 0 ? 1 : 3), depth
    elseif t isa DataType && t.name !== f.name && t.name !== Function.name &&
           t.name !== Any.name && t.name !== Tuple.name
        return (depth == 0 ? 2 : 3), depth
    elseif depth == 0 && t isa Union && t.a isa Core.TypeEq && t.b isa Core.TypeEq &&
           t.a.T isa DataType && t.b.T isa DataType
        @assert m.sig === Tuple{Union{Type{Int8},Type{UInt8}},Char}
        return 4, depth
    end
    5, depth
end

# A narrow arity test. Matching the shorter prefix incurs no doubtful answer.
function longer(m, q)
    m.sig isa DataType || return false
    xs, ys = q.parameters, m.sig.parameters
    length(xs) + 1 == length(ys) && all(simple, xs) && all(simple, ys) &&
        all(i -> xs[i] === ys[i], eachindex(xs))
end

function arg(t)
    t === Tuple{Int64,Int64} && return "Tuple64"
    t isa Core.TypeEgal && t.T === Int64 && return "OnlyInt64"
    t isa Core.TypeEgal && t.T === UInt64 && return "OnlyUInt64"
    @assert t in (Int64, UInt64, UInt16, Bool, Symbol, Module)
    string(t)
end

function survey(ms)
    buckets, broad = partition(ms)
    @assert length(ms) == 27539 && length(buckets) == 9105 && length(broad) == 3696
    Toy.run(gcd, Any[12, 18], Base.get_world_counter()) do st
        nothing
    end
    qs = sort(collect(Toy.QUESTIONS); by=string)
    @assert length(qs) == 35
    seen = Set{Tuple{Symbol,String}}()
    sums = zeros(Int, 6)
    maxdepth = 0
    println("fn\targs\tafterType\tafterNamed\tafterWhere\tafterUnion\tbucket\tafterArity")
    for q in qs
        @assert q isa DataType && q.name === Tuple.name
        f = q.parameters[1]
        @assert simple(f) && !isabstracttype(f) && f.name.wrapper === f
        @assert supertype(f) === Function && supertype(Function) === Any
        @assert !(f in (DataType, UnionAll, Union, Core.TypeofBottom, Core.TypeEq, Core.TypeEgal))
        name = nameof(f.instance)
        @assert typeof(getfield(Base, name)) === f
        args = join(map(arg, q.parameters[2:end]), ",")
        push!(seen, (name, args))
        drops = zeros(Int, 5)
        for m in broad
            k, depth = stage(m, f)
            drops[k] += 1
            maxdepth = max(maxdepth, depth)
        end
        plain = buckets[f]
        n = length(plain)
        counts = [length(broad) .- cumsum(drops[1:4]); n; n - count(m -> longer(m, q), plain)]
        println(join((name, args, counts...), '\t'))
        sums .+= counts
    end
    @assert length(seen) == length(qs)
    println(stderr, (; methods=length(ms), broad=length(broad), questions=length(qs), maxdepth, sums))
end
survey(rows)
