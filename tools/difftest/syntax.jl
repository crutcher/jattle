# Operations of syntax's driver, for oracle.jl: JuliaSyntax's diagnostics.

const JS = Base.JuliaSyntax

text_of(t) = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))

const OPS = Dict(
    # If t's bytes are one float literal, the diagnostics of parsing it, as `level message`, or `none`.
    "float" => t -> begin
        s = text_of(t)
        # The raw lexer's kinds: JS.tokenize validates too, and an overflow is then an error kind.
        kinds = [JS.kind(x) for x in JS.Tokenize.tokenize(s) if JS.kind(x) != JS.Kind("EndMarker")]
        (length(kinds) == 1 && kinds[1] in (JS.Kind("Float"), JS.Kind("Float32"))) || return :notfloat
        ps = JS.ParseStream(s)
        JS.parse!(ps; rule = :atom)
        isempty(ps.diagnostics) ? :none : join(("$(d.level) $(d.message)" for d in ps.diagnostics), "; ")
    end,
)
