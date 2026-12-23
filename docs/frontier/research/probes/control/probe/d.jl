function f(x)
    error("in task")
end
t = @async f(1)
wait(t)
