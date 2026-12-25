# Operations of ast's driver, for oracle.jl: JuliaSyntax's `Expr`, as an S-expression.

const JS = Base.JuliaSyntax


sx(x::Symbol) = ":" * string(x)
sx(x::Bool) = string(x)
sx(x::Integer) = string(x)
sx(x::AbstractFloat) = "float"
# A string as `s` and its bytes in hex; a character as `c` and its 32 bits in eight hex digits (#70).
sx(x::String) = "s" * bytes2hex(codeunits(x))
sx(x::Char) = "c" * string(reinterpret(UInt32, x), base = 16, pad = 8)
# A `QuoteNode` as `(QuoteNode x)`, a `GlobalRef` as `(GlobalRef :Core :@cmd)`, and the value `nothing`
# (#296 layer 6).
sx(x::QuoteNode) = "(QuoteNode " * sx(x.value) * ")"
sx(x::GlobalRef) = "(GlobalRef :" * string(nameof(x.mod)) * " :" * string(x.name) * ")"
sx(::Nothing) = "nothing"
sx(e::Expr) = "(" * join([string(e.head); [sx(a) for a in e.args if !(a isa LineNumberNode)]], " ") * ")"
sx(x) = "?" * string(typeof(x))

const OPS = Dict(
    # The name Julia makes of a name's text (#527): JuliaSyntax's normalization, as hex bytes.
    "symbol" => t -> bytes2hex(codeunits(JS.normalize_identifier(text_of(t)))),
    # The Expr of t's parse, line numbers removed, or `error` if the parse has an error.
    "expr" => t -> begin
        e = try
            JS.parseall(Expr, text_of(t))
        catch err
            err isa JS.ParseError ? nothing : rethrow()
        end
        e === nothing && return :error
        Base.remove_linenums!(e)
        sx(e)
    end,
)
