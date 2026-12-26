# Compare the running thread and the binding left after the switch back.
function t005()
    a = @async Threads.threadid()
    x = (fetch(a), Threads.threadid(a), a.sticky)
    b = Threads.@spawn Threads.threadid()
    (x, (fetch(b), Threads.threadid(b), b.sticky))
end
