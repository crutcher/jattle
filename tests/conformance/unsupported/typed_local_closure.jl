# A closure that assigns a captured typed local (#2080): 1.14 converts there too, but a closure in a
# function that captures its variables isn't supported yet.
# Lifted by: #1658
function f8()
    local q::Int = 1
    g() = (q = 2.0)
    g()
    q
end
println(f8(), " ", typeof(f8()))
