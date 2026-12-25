# A builtin type called with an argument it has no method for (#1649): Julia names it as a type
# constructed, and lists Base's first three constructors of it.
println(Int64(2.0))
Int64(nothing)
