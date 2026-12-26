function check(f, name, expression)
    a = try
        repr(f())
    catch e
        sprint(showerror, e)
    end
    println(name, '\t', expression, '\t', replace(a, "\n"=>"\\n", "\t"=>"\\t"))
end
macro trycall(key, expr)
    :(check(() -> $(esc(expr)), $(string(key)), $(string(expr))))
end
