# A `module` block, and a name read through it (epic #30, M11).
# Lifted by: #30
println(1)
module Inner
f() = 2
end
println(Inner.f())
