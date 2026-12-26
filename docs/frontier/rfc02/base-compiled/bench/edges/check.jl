# Run with Julia -O1 --startup-file=no --threads=1 and the built edges binary
# as the sole argument. Compare values and exception kinds, excluding messages.
function check(io, f, args...)
    actual = readline(io)
    expected = try
        v = f(args...)
        v isa Tuple ? "0 $(unsigned(v[1])) $(unsigned(v[2]))" : "0 $(unsigned(Int(v)))"
    catch err
        err isa OverflowError ? "1" : err isa DivideError ? "2" : rethrow()
    end
    actual == expected || error("$f$args gave [$actual], expected [$expected]")
    return expected[1]
end

function compare(io)
    counts = Dict('0'=>0, '1'=>0, '2'=>0)
    seen = Set{Tuple{Int64,Int64}}()
    for _ in 1:(16^2 + 1024)
        x, y = reinterpret.(Int64, parse.(UInt64, split(readline(io))))
        push!(seen, (x, y))
        if x != 0 && y != 0 && x != typemin(Int64)
            counts[check(io, Base._gcd, x, y)] += 1
        end
        for f in (gcd, lcm, mod, rem, div, fld, cld, divrem, flipsign, copysign)
            counts[check(io, f, x, y)] += 1
        end
        for f in (abs, trailing_zeros, iseven, isodd)
            counts[check(io, f, x)] += 1
        end
    end
    @assert eof(io)
    @assert length(seen) == 16^2 + 1024
    edges = (typemin(Int64), typemax(Int64), -1, 0, 1, 3037000499, 3037000500)
    @assert all((x, y) in seen for x in edges, y in edges)
    println("$(length(seen)) pairs, $(counts['0']) values, $(counts['1']) OverflowError, $(counts['2']) DivideError")
end

open(compare, `$(only(ARGS))`)
