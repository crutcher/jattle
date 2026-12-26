# `cglobal` takes one or two arguments: three are a syntax error from lowering (#2083).
println(1)
cglobal(:jl_options, Int, 1)
