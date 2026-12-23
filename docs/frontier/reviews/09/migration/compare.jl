# Compares crates/util/unicode's `is_print` with the reference Julia's `isprint` on every code point, 0 to
# U+10FFFF: the exhaustive test of RFC 09's Proposal, for the table that item 4 moved.
#
#   bazel run //docs/frontier/reviews/09/migration/driver:print_dump_unproved > DUMP
#   $JULIA compare.jl DUMP
#
# DUMP holds one byte per code point, 1 or 0, as the driver writes it. Prints how many differ, and the
# first ten.
const REFERENCE = v"1.14.0-rc1"
VERSION == REFERENCE || error("the reference is Julia $REFERENCE, and this is $VERSION")
got = read(ARGS[1])
length(got) == 0x110000 || error("expected 1114112 bytes, got $(length(got))")
bad = UInt32[]
for u in 0x0:0x10ffff
    got[u + 1] == UInt8(isprint(Char(u))) || push!(bad, u)
end
println(length(bad), " of 1114112 differ")
for u in first(bad, 10)
    println("  U+", string(u, base = 16, pad = 4), ": unicode ", got[u + 1], ", Julia ", isprint(Char(u)))
end
exit(isempty(bad) ? 0 : 1)
