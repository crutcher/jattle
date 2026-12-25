@async (println("in task"))
println("main")
t = @task println("task2")
schedule(t); println("after schedule"); wait(t)
@sync begin
  @async begin println("A1"); yield(); println("A2") end
  @async begin println("B1"); yield(); println("B2") end
end
