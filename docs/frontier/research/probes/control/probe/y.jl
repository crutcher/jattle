const ran = Ref(false)
schedule(@task ran[] = true)
println("x")
Core.println("task ran during println: ", ran[])
ran[] = false
schedule(@task ran[] = true)
for i in 1:1000; end
Core.println("task ran during loop: ", ran[])
