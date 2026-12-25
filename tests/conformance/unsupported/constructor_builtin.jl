# A builtin type's constructor that Verne lacks (#1052, now #1104): refused, where dispatch finds no method. Once a
# function was defined, Verne said that no constructors have been defined for `Integer`.
# Lifted by: #1104
f(x) = x
println(Integer(1))
