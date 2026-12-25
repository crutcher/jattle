# julia native.jl FILE OUT: rc1's own `include` of a program, `main` if it is marked with `@main`, and how it ended: `ok`, or the
# first line of the exception.
let (path, out) = ARGS
    failure = try
        Base.include(Main, abspath(path))
        if Base.invokelatest(Base.should_use_main_entrypoint)
            status = Base.invokelatest(Base.invokelatest(getglobal, Main, :main), String[])
            atexit(() -> exit(something(status, 0)))
        end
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
