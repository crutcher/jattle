# unicode's functions (crates/util/unicode), for tools/julia/difftest/oracle.jl: each takes a code point in
# hex and answers as Julia does on the `Char` with that code point, or `:error` past 0x1fffff, where a
# `Char` would be malformed. Run as a script, it answers `runs NAME` lines instead, as the driver does:
# every run of NAME's answers over the code points 0 to 0x1fffff, `start value` in hex a line, then
# `end`. tools/shell/unicode_check.sh compares the two on every code point (#1452).
#
#   tools/shell/julia_probe.sh tools/julia/difftest/unicode.jl < requests

const LAST = 0x1fffff

point(f) = p -> p <= LAST ? f(Char(UInt32(p))) : :error

OPS = Dict(
    "isprint" => point(isprint),
    "category" => point(c -> Int(Base.Unicode.category_code(c))),
    "isspace" => point(isspace),
    "isletter" => point(isletter),
    "isnumeric" => point(isnumeric),
    "ispunct" => point(ispunct),
    "isassigned" => point(Base.Unicode.isassigned),
    "textwidth" => point(textwidth),
    "uppercase" => point(c -> Int(codepoint(uppercase(c)))),
    "lowercase" => point(c -> Int(codepoint(lowercase(c)))),
    "titlecase" => point(c -> Int(codepoint(titlecase(c)))),
    # What each mapping adds to the code point, as a 32-bit word: the sweep compares these, whose runs are
    # few, where the code points themselves change at every one (#2000).
    "uppershift" => point(c -> Int((UInt32(codepoint(uppercase(c))) - codepoint(c)) % UInt32)),
    "lowershift" => point(c -> Int((UInt32(codepoint(lowercase(c))) - codepoint(c)) % UInt32)),
    "titleshift" => point(c -> Int((UInt32(codepoint(titlecase(c))) - codepoint(c)) % UInt32)),
    "isuppercase" => point(isuppercase),
    "islowercase" => point(islowercase),
)

hex(x::Bool) = x ? "1" : "0"
hex(x::Integer) = string(x, base = 16)

if abspath(PROGRAM_FILE) == @__FILE__
    for line in eachline(stdin)
        words = split(line)
        length(words) == 2 && words[1] == "runs" || continue
        f = get(OPS, words[2], nothing)
        if f === nothing
            println("unknown")
            continue
        end
        local value = nothing
        for u in 0x0:LAST
            v = f(u)
            v == value && continue
            value = v
            println(hex(u), " ", hex(v))
        end
        println("end")
    end
end
