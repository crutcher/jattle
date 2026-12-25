# julia native.jl FILE OUT: rc1's own `include` of a program, and how it ended: `ok`, or the first line of the exception.
let (path, out) = ARGS
    failure = try
        Base.include(Main, abspath(path))
        nothing
    catch e
        e
    end
    while failure isa LoadError
        failure = failure.error
    end
    flush(stdout)
    write(out, failure === nothing ? "ok" : first(split(Base.invokelatest(sprint, showerror, failure), '\n')), "\n")
end
