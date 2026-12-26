# Keep one Julia process warm and time all three engines each round.
VERSION == v"1.14.0-rc1" || error("expected Julia 1.14.0-rc1")
include(joinpath(@__DIR__, "..", "..", "unknown-inputs", "programs.jl"))
using Base: blackbox

function sample(trial, name, f::F, x, y::T=nothing) where {F,T}
    calls = 512
    expected = isnothing(y) ? f(x) : f(x, y)
    start = time_ns()
    for _ in 1:calls
        v = isnothing(y) ? f(blackbox(x)) : f(blackbox(x), blackbox(y))
        blackbox(v) == expected || error("inconsistent result for $name")
    end
    ns = time_ns() - start
    println("$trial\tjulia\t$name\t$calls\t$ns\t-\t$(unsigned(expected))")
end

function trials(bench)
    for trial in 0:41, slot in 0:2
        engine = mod(trial + slot, 3)
        if engine == 0
            sample(trial, "s", s, 4096)
            sample(trial, "gcds", gcds, 8193, 8191)
            sample(trial, "power", power, 3, 6148914691236517205)
            sample(trial, "pairs", pairs, 91)
            sample(trial, "twice", twice, 2048)
            sample(trial, "total", total, fill(1, 1024))
            sample(trial, "Base.gcd", Base.gcd, 4611686018427387903, 1)
        else
            cmd = engine == 1 ? `$bench` : `$bench interpreted`
            for row in split(chomp(read(cmd, String)), '\n')
                println("$trial\t$row")
            end
        end
    end
end

trials(only(ARGS))
