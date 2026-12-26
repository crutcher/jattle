# The reference for an example: what rc1 shows for its inputs, each evaluated at top level as the REPL's driver would.
# The names here are ones that no example has: a `try` that assigns a plain `x` warns, once an example has made a global `x`.
for s in split(read(ARGS[1], String), "\n\x01\n"; keepempty = false)
    Core.eval(Main, :(try
        yardstick_value = include_string(Main, $(String(s)), "REPL")
        (yardstick_value === nothing || endswith(rstrip($s), ';')) || Base.invokelatest(show, IOContext(stdout, :limit => true, :module => Main), MIME("text/plain"), yardstick_value)
        (yardstick_value === nothing || endswith(rstrip($s), ';')) || println()
    catch yardstick_error
        while yardstick_error isa LoadError; yardstick_error = yardstick_error.error; end
        print("ERROR: "); Base.invokelatest(showerror, stdout, yardstick_error); println()
    end))
end
