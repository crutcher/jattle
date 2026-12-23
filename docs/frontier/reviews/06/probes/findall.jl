# findall over a generator consults inference; over an array or a tuple it does not (RFC 06, Problem).
# Run: julia +1.14.0-rc1 findall.jl; with `-L ../counter.jl` and COUNT_OUT=FILE to record the consultations.
println(findall(x -> x > 5, (x for x in [1, 2])))
println(findall(x -> x > 5, [1, 2]))
println(findall(x -> x > 5, (1, 2)))
