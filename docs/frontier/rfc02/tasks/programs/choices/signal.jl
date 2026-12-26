# Send a single SIGINT after the marker. A file exits by default.
if ARGS == ["catch"]
    Base.exit_on_sigint(false)
end
function sleeper()
    try
        println("ready")
        flush(stdout)
        sleep(20)
        :timer
    catch e
        e isa InterruptException ? :child : :other
    end
end
function observe()
    t = @async sleeper()
    try
        fetch(t)
    catch e
        e isa InterruptException ? :root : :failed
    end
end
println(observe())
