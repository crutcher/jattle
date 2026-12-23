# Core's builtins that read the definitions are function values (#740, layer 3a-ii): they print as
# Julia prints them, and are the same value through a variable.
println(isa)
println(typeof)
println(<:)
f = isa
println(f === isa)
println(typeof === typeof)
