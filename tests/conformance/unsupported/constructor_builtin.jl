# A builtin type's constructor that Verne lacks (#1052): refused, where dispatch finds no method. Once a
# function was defined, Verne said that no constructors have been defined for `Integer`.
f(x) = x
println(Integer(1))
