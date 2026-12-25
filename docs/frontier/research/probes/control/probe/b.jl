function f()
    try
        return 1
    finally
        println("fin")
    end
end
println(f())
function h()
    try
        error("a")
    catch e
        try
            error("b")
        catch e2
            for (x,bt) in current_exceptions()
                println(x)
            end
        end
        println(length(current_exceptions()), " ", e)
    end
    println(length(current_exceptions()))
end
h()
r = try 1 catch; 2 else 3 finally println("F") end
println(r)
function k()
    for i in 1:3
        try
            i == 2 && break
            continue
        finally
            println("fin ", i)
        end
    end
end
k()
function w()
    try
        try error("x") finally println("inner") ; end
    catch e
        println("caught ", e)
    end
    try
        return 1
    finally
        return 2
    end
end
println(w())
so(n) = so(n+1)
try so(0) catch e; println(typeof(e), " | ", sprint(showerror, e)) end
function g2()
    @goto out
    @label out
    1
end
println(g2())
for code in Any[:(function z() try @goto L finally end; @label L end), :(function z() @goto L; try @label L finally end end)]
    try eval(code); println("ok") catch e; println(sprint(showerror,e)) end
end
println(InterruptException)
