# A character past ASCII plus an integer past Int32 (#1643): InexactError: trunc(Int32, y).
println('é' + 2^40)
