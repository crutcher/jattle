# A builtin type called through a value (#1649), and by its alias `Int`.
T = Bool
println(T(1.0), Int(true))
Int(T)
