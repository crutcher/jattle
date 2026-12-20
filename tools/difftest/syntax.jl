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
    # t parsed whole, and each diagnostic, in order, as `first,last,level,message;`, or `-`.
    "validate" => t -> begin
        ps = JS.ParseStream(text_of(t))
        JS.parse!(ps; rule = :all)
        isempty(ps.diagnostics) ? "-" : join(("$(d.first_byte),$(d.last_byte),$(d.level),$(d.message);" for d in ps.diagnostics))
    end,
    # repr of t's first character, and of t as a string of invalid bytes, as bytes in hex.
    "reprchar" => t -> bytes2hex(codeunits(repr(String(text_of(t))[1]))),
    "reprinvalid" => t -> bytes2hex(codeunits(repr(String(text_of(t))))),
    # t's escapes decoded by unescape_julia_string: the bytes in hex (or `-`), 1 if any was bad, and
    # each diagnostic as `first,last,message;`.
    "unescape" => t -> begin
        buf = Vector{UInt8}(text_of(t))
        io = IOBuffer()
        ds = JS.Diagnostic[]
        bad = JS.unescape_julia_string(io, buf, 1, length(buf) + 1, ds)
        bytes = take!(io)
        out = isempty(bytes) ? "-" : bytes2hex(bytes)
        out * (bad ? " 1" : " 0") * join((" $(d.first_byte),$(d.last_byte),$(d.message);" for d in ds))
    end,
)
