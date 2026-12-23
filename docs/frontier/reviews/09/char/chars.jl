# Julia's characters of each byte string: offset, ncodeunits, the Char as a UInt32, isvalid.
# Usage: julia +1.14.0-rc1 chars.jl <strings.hex> <out.tsv>   (one hex string per line)
inp, out = ARGS
open(out, "w") do io
    for line in eachline(inp)
        s = String(hex2bytes(line))
        parts = String[]
        for i in eachindex(s)
            c = s[i]
            push!(parts, string(i - 1, ":", ncodeunits(c), ":", string(reinterpret(UInt32, c), base = 16), ":", Int(isvalid(c))))
        end
        println(io, line, '\t', length(s), '\t', Int(isvalid(s)), '\t', join(parts, ' '))
    end
end
