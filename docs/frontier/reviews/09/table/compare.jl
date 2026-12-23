# Compares the table's lookup with the reference Julia's `Base.Unicode.category_code` on every code
# point, 0 to U+10FFFF: the exhaustive test of RFC 09's follow-up, item 2.
#
#   bazel run //docs/frontier/reviews/09/table/driver:table_dump_unproved > DUMP
#   $JULIA compare.jl DUMP
#
# DUMP holds one byte per code point, as the driver writes it. Prints how many differ, and the first ten.
const REFERENCE = v"1.14.0-rc1"
VERSION == REFERENCE || error("the reference is Julia $REFERENCE, and this is $VERSION")
got = read(ARGS[1])
length(got) == 0x110000 || error("expected 1114112 bytes, got $(length(got))")
bad = UInt32[]
for u in 0x0:0x10ffff
    want = Base.Unicode.category_code(Char(u))
    got[u + 1] == want || push!(bad, u)
end
println(length(bad), " of 1114112 differ")
for u in first(bad, 10)
    println("  U+", string(u, base = 16, pad = 4), ": table ", got[u + 1], ", Julia ", Base.Unicode.category_code(Char(u)))
end
exit(isempty(bad) ? 0 : 1)
