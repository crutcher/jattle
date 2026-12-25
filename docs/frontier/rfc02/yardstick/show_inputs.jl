# The reference for an example: what rc1 shows for its inputs, each evaluated at top level as the REPL's driver would.
for s in split(read(ARGS[1], String), "\n\x01\n"; keepempty = false)
    Core.eval(Main, :(try
        x = include_string(Main, $(String(s)), "REPL")
        (x === nothing || endswith(rstrip($s), ';')) || Base.invokelatest(show, IOContext(stdout, :limit => true, :module => Main), MIME("text/plain"), x)
        (x === nothing || endswith(rstrip($s), ';')) || println()
    catch e
        while e isa LoadError; e = e.error; end
        print("ERROR: "); Base.invokelatest(showerror, stdout, e); println()
    end))
end
