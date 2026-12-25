# julia native.jl FILE OUT: rc1's own `include` of a program, `main` if it is marked with `@main`, and how it ended: `ok`, or the
# first line of the exception. No closure in here: `Main` numbers them, and the program is to have the first.
let (path, out) = ARGS
    status = 0
    failure = try
        Base.include(Main, abspath(path))
        if Base.invokelatest(Base.should_use_main_entrypoint)
            status = Base.invokelatest(Base.invokelatest(getglobal, Main, :main), String[])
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
    exit(something(status, 0))
end
