# Follow-up item 3. Reads `xbits` lines (exp_model.py gen) from ARGS[1]; prints `xbits bits(exp(x))`
# with x known only at run time, so no constant is folded. With `table`, prints Base.Math.J_TABLE
# (base/special/exp.jl:125), one entry per line, for exp_model.py.
function main(path)
    out = IOBuffer()
    for line in eachline(path)
        a = parse(UInt64, line)
        x = reinterpret(Float64, a)
        println(out, a, ' ', reinterpret(UInt64, exp(x)))
    end
    write(stdout, take!(out))
end
if ARGS[1] == "table"
    foreach(j -> println(repr(j)), Base.Math.J_TABLE)
else
    main(ARGS[1])
end
