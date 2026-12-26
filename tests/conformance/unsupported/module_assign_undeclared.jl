# A name Main has no binding for, assigned through the module (#2352): 1.14's "Global Main.zz does not exist"
# error, or the global a `global zz` declared. Verne's lowering doesn't record such declarations yet, so it
# refuses both rather than guess.
# Lifted by: #2525
global d
Main.d = 1
println(d)
