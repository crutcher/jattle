# Checks every entry of a file of loops, and prints one line for each:
#
#     julia --startup-file=no check.jl [pool.jl | set.jl | sealed.jl] [entry names...]
#
# - the return type is concrete for the types of the arguments,
# - two runs on fresh inputs give the same bits (the result and the arguments, after the run),
#   for n = 1, 7, 100 and 4096; the hash is over those four,
# - `bad` throws, both times the same type,
# - a run at n = 4096 takes less than 50 ms (the best of 5, compiled).
#
# The hashes are for one machine: exp, log, sin and muladd may round differently elsewhere.

const FILE = isempty(ARGS) ? "pool.jl" : ARGS[1]
const LOOPS = include(joinpath(@__DIR__, FILE))
const SIZES = (1, 7, 100, 4096)
const LIMIT = 0.050

# A hash of the bits of a value: splitmix64 over its words
function stir(h::UInt64, w::UInt64)
    z = (h ⊻ w) + 0x9e3779b97f4a7c15
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end

digest(h, x::Union{Bool, Base.BitInteger}) = stir(h, x % UInt64)
digest(h, x::Float64) = stir(h, reinterpret(UInt64, x))
digest(h, x::Float32) = stir(h, UInt64(reinterpret(UInt32, x)))
digest(h, x::String) = digest(h, Vector{UInt8}(x))
digest(h, x::BitArray) = digest(stir(h, length(x) % UInt64), x.chunks)
function digest(h, x::AbstractArray)
    for d in size(x)
        h = stir(h, d % UInt64)
    end
    for v in x
        h = digest(h, v)
    end
    return h
end
# tuples and structs: their fields; `nothing`, functions and orderings have none
function digest(h, x)
    for i in 1:nfields(x)
        h = digest(h, getfield(x, i))
    end
    return h
end

function run(m, n)
    args = Base.invokelatest(m.args, n)
    result = Base.invokelatest(m.f, args...)
    return digest(digest(UInt64(n), result), args)
end

function thrown(m, n)
    args = Base.invokelatest(m.bad, n)
    try
        Base.invokelatest(m.f, args...)
    catch err
        return err
    end
    return nothing
end

function besttime(m, n)
    best = Inf
    for _ in 1:5
        args = m.args(n)
        f = m.f
        best = min(best, @elapsed f(args...))
    end
    return best
end

function check(m)
    problems = String[]
    types = Base.return_types(m.f, typeof(m.args(7)))
    if length(types) != 1 || !isconcretetype(types[1])
        push!(problems, "return type is not concrete: $types")
    end
    hash = zero(UInt64)
    for n in SIZES
        a, b = run(m, n), run(m, n)
        a == b || push!(problems, "two runs differ at n = $n")
        hash = stir(hash, a)
    end
    exception = "-"
    if isdefined(m, :bad)
        for n in SIZES
            a, b = thrown(m, n), thrown(m, n)
            if a === nothing || b === nothing
                push!(problems, "bad($n) does not throw")
            else
                typeof(a) == typeof(b) || push!(problems, "bad($n) throws different types")
                exception = string(nameof(typeof(a)))
            end
        end
    end
    time = besttime(m, last(SIZES))
    time < LIMIT || push!(problems, "too slow")
    return (; type = types[1], hash, exception, time, problems)
end

function main(names)
    failed = 0
    entries = filter(m -> isempty(names) || String(nameof(m)) in names, LOOPS.ENTRIES)
    for m in entries
        r = check(m)
        println(rpad(nameof(m), 20), string(r.hash, base = 16, pad = 16), "  ",
                lpad(round(r.time * 1e6, digits = 1), 8), " us  ", rpad(r.exception, 20), r.type)
        for p in r.problems
            println("    FAILED: ", p)
        end
        failed += !isempty(r.problems)
    end
    println(length(entries), " entries, ", failed, " failed")
    return failed == 0
end

exit(Base.invokelatest(main, ARGS[2:end]) ? 0 : 1)
