# Same calls as src/main.rt. Exclude printing, warm-up and startup.
include(joinpath(@__DIR__, "..", "..", "unknown-inputs", "programs.jl"))
using Base: blackbox

function measure(repeats)
    for trial in 0:5
        start = time_ns()
        v = blackbox(gcds(blackbox(1000003), blackbox(1)))
        elapsed = time_ns() - start
        println("gcds $trial 1 $elapsed $(unsigned(v))")

        start = time_ns()
        v = blackbox(s(blackbox(10000000)))
        elapsed = time_ns() - start
        println("s $trial 1 $elapsed $(unsigned(v))")

        start = time_ns()
        v = 0
        for _ in 1:repeats
            v = blackbox(power(blackbox(3), blackbox(6148914691236517205)))
        end
        elapsed = time_ns() - start
        println("power $trial $repeats $elapsed $(unsigned(v))")

        start = time_ns()
        v = blackbox(pairs(blackbox(2000)))
        elapsed = time_ns() - start
        println("pairs $trial 1 $elapsed $(unsigned(v))")
    end
end

measure(parse(Int, only(ARGS)))
