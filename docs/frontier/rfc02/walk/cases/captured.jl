q = 1
function f()
    q = 5
    h = z -> begin
        w = z + 1
        w
    end
    h(2) + q
end
println(f())
