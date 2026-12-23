# Reads `xbits n` lines (pow_model.py gen) from ARGS[1]; prints `xbits n bits(x^n)` with x and n
# known only at run time, so no constant is folded.
function main(path)
    out = IOBuffer()
    for line in eachline(path)
        a, b = split(line)
        x = reinterpret(Float64, parse(UInt64, a)); n = parse(Int, b)
        println(out, a, ' ', n, ' ', reinterpret(UInt64, x^n))
    end
    write(stdout, take!(out))
end
main(ARGS[1])
