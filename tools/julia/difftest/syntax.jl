# Operations of syntax's driver, for oracle.jl: JuliaSyntax's diagnostics.

const JS = Base.JuliaSyntax

# parse_julia_literal of all of t's bytes as a leaf of kind k with flags f.
literal_of(t, k, f) = (buf = Vector{UInt8}(text_of(t)); JS.parse_julia_literal(buf, JS.SyntaxHead(JS.Kind(k), f), 1:length(buf)))

# A string chunk's value as its bytes in hex (`-` for none), or `error` for a bad escape.
string_lit(t, k, f) = (v = literal_of(t, k, f); v isa String ? (isempty(v) ? "-" : bytes2hex(codeunits(v))) : "error")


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
    # JuliaSyntax's trees are one tree over the source by construction (#21): the driver checks its own.
    "wellformed" => t -> "1",
    # The parse's leaves follow its tokens (#634): always, in JuliaSyntax.
    "aligned" => t -> "1",
    # If t is one integer literal, its value (as JuliaSyntax parses it) in hex, its base and how many
    # digits it has, or `notint`.
    "int" => t -> begin
        s = text_of(t)
        kinds = [JS.kind(x) for x in JS.Tokenize.tokenize(s) if JS.kind(x) != JS.Kind("EndMarker")]
        (length(kinds) == 1 && kinds[1] in JS.Kind.(("Integer", "HexInt", "BinInt", "OctInt"))) || return :notint
        v = BigInt(JS.parsestmt(JS.SyntaxNode, s).val)
        lower = lowercase(s)
        base = startswith(lower, "0x") ? 16 : startswith(lower, "0b") ? 2 : startswith(lower, "0o") ? 8 : 10
        body = base == 10 ? s : s[3:end]
        "$(string(v, base = 16)) $base $(count(!=('_'), body))"
    end,
    # If t is one float literal, its exact value, from its text, as a reduced fraction in hex, or
    # `notfloat`.
    "scaled" => t -> begin
        s = text_of(t)
        kinds = [JS.kind(x) for x in JS.Tokenize.tokenize(s) if JS.kind(x) != JS.Kind("EndMarker")]
        (length(kinds) == 1 && kinds[1] in (JS.Kind("Float"), JS.Kind("Float32"))) || return :notfloat
        u = lowercase(replace(s, "_" => ""))
        hex = startswith(u, "0x")
        body = hex ? u[3:end] : u
        cut = findfirst(c -> c in (hex ? ('p',) : ('e', 'f')), body)
        mantissa = cut === nothing ? body : body[1:cut-1]
        exponent = cut === nothing ? 0 : parse(Int, body[cut+1:end])
        whole, frac = occursin('.', mantissa) ? split(mantissa, '.'; limit = 2) : (mantissa, "")
        digits = whole * frac
        m = isempty(digits) ? big(0) : parse(BigInt, digits; base = hex ? 16 : 10)
        q = hex ? m * (big(2) // 1)^(exponent - 4 * length(frac)) : m * (big(10) // 1)^(exponent - length(frac))
        "$(string(numerator(q), base = 16))/$(string(denominator(q), base = 16))"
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
    # A string chunk's value (#70), as parse_julia_literal gives it a String leaf, a raw one, and a raw
    # CmdString.
    "strlit" => t -> string_lit(t, "String", 0x0000),
    "rawstr" => t -> string_lit(t, "String", JS.RAW_STRING_FLAG),
    "rawcmd" => t -> string_lit(t, "CmdString", JS.RAW_STRING_FLAG),
    # A character literal's value from the text between its quotes (#70): its 32 bits in hex, or
    # `error` (parse_julia_literal's ErrorVal, or the EOFError of reading no bytes).
    "charlit" => t -> begin
        v = try literal_of(t, "Char", 0x0000) catch e; e isa EOFError || rethrow(); nothing end
        v isa Char ? string(reinterpret(UInt32, v), base = 16, pad = 8) : "error"
    end,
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
