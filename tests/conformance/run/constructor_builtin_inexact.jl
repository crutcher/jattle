# A builtin abstract number type's constructor, of a value its concrete type can't hold (#1104): Julia's
# `InexactError`, which names that type, as `convert`'s does.
f(x) = x
println(Integer(2.0))
Integer(2.5)
