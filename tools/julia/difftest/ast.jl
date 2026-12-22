# Operations of ast's driver, for oracle.jl: JuliaSyntax's `Expr`, as an S-expression.

const JS = Base.JuliaSyntax

text_of(t) = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))

sx(x::Symbol) = ":" * string(x)
sx(x::Bool) = string(x)
sx(x::Integer) = string(x)
sx(x::AbstractFloat) = "float"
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
