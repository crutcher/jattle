# Operations of cli's driver, for oracle.jl: a syntax error's report, as JuliaSyntax renders it (#533).

const JS = Base.JuliaSyntax

text_of(t) = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))

# The text of t's ParseError, as `showerror` writes it, the file named FILE, as hex bytes; `ok` if t
# parses with no error. Warnings alone raise nothing, as in `include`.
function showerror_of(t)
    try
        JS.parseall(JS.SyntaxNode, text_of(t); filename = "FILE", ignore_warnings = true)
        "ok"
    catch err
        err isa JS.ParseError || rethrow()
        bytes2hex(codeunits(sprint(showerror, err)))
    end
end

const OPS = Dict(
    # On text dense in what the report draws (tabs, wide characters, ranges over several lines).
    "showerror" => showerror_of,
    # On Julia-shaped text dense in diagnostics.
    "showerrorany" => showerror_of,
)
