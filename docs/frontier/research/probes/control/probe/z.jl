mutable struct L; end
t = @task begin
    try
        error("inner")
    catch
        yield()
        println("in task sees ", current_exceptions() |> length)
        rethrow()
    end
end
schedule(t); yield()
try error("main") catch; yield(); println("main sees ", length(current_exceptions()), " ", current_exceptions()[end].exception) end
try wait(t) catch e; println(typeof(e), " ", istaskfailed(e.task)) end
ch = Channel{Int}(0)
@async (put!(ch, 1); put!(ch, 2); close(ch))
for x in ch; println("got ", x); end
t = @task wait()
schedule(t)
yield()
println("done")
println("end")
