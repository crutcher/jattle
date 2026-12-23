# The operation of tools/shell/lower_probe.sh, for oracle.jl (#794): lower.jl's, and `probe`. It is apart
# from lower.jl because difftest compares every operation of that table with the driver.

include(joinpath(@__DIR__, "lower.jl"))

# The answer `scopes` gives, and under it Julia's own words, which are the error, or the warnings and the
# lowered code. In hex, since an answer is one line. The program runs, so what it prints is dropped: it
# would mix with the answers.
function probe(known, t)
    text = redirect_stdout(devnull) do
        said = [scopes(known, t)]
        src = text_of(t)
        ex = try
            Meta.parse(src; raise = true)
        catch e
            return join(push!(said, sprint(showerror, e)), "\n")
        end
        # Unfinished source isn't an error to `Meta.parse`, and `scopes` answers for it as for a program.
        ex isa Expr && ex.head == :incomplete && return "error\n" * sprint(showerror, ex.args[1])
        low = lowering(known, src, ex)
        low.err === nothing || return join(push!(said, low.err), "\n")
        code = low.code isa Expr && low.code.head == :thunk ? low.code.args[1] : low.code
        join([said; "warning: " .* low.warnings; sprint(show, code)], "\n")
    end
    bytes2hex(codeunits(text))
end

OPS["probe"] = probe
