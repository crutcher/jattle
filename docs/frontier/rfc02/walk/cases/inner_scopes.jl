function f()
    g = y -> begin
        let y = 2
            println("in ", y)
        end
        println(y)
    end
    g(5)
end
f()
