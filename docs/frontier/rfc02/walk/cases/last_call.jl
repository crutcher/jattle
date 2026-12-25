g(n) = n + 1
q = 1
function f(a)
    if a == 1
        0
    elseif a > 9 || g(a) == 0
        g(1)
    else
        let q = 5
            g(q)
        end
    end
end
println(f(2))
