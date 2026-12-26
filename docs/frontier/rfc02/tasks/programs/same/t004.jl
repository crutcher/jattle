# The lock and the handshake make the wait known to the notifier.
function t004()
    c = Threads.Condition()
    ready = Channel{Nothing}(1)
    t = @async lock(c) do
        put!(ready, nothing)
        try
            wait(c)
        catch e
            (e === :wake, islocked(c))
        end
    end
    take!(ready)
    n = lock(c) do
        (notify(c, :wake; error=true), istaskdone(t), notify(c))
    end
    (n, fetch(t))
end
