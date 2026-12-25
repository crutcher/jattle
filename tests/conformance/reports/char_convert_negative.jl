# A character past ASCII minus its code point and more (#1643): the Int32 sum is negative,
# InexactError: convert(UInt32, s).
println('é' - 233)
println('é' - 1000)
