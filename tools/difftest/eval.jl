# Operations of eval's driver, for oracle.jl: Julia's builtins called by name on Int64, Bool and
# nothing, with what they print.

const NAMES = ["+", "-", "*", "÷", "div", "%", "rem", "mod", "fld", "cld", "&", "|", "⊻", "xor", "<<", ">>", ">>>", "==", "!=", "≠", "<", "<=", "≤", ">", ">=", "≥", "===", "≡", "!==", "≢", "!", "~", "println", "print", "/", "Float64", "Int64", "Bool"]

value(tag, w) = tag == 0 ? reinterpret(Int64, UInt64(w)) : tag == 1 ? isodd(w) : tag == 3 ? reinterpret(Float64, UInt64(w)) : nothing

show_value(x::Int64) = "i" * string(reinterpret(UInt64, x), base = 16)
show_value(x::Bool) = string(x)
show_value(::Nothing) = "nothing"
show_value(x::Float64) = "f" * string(reinterpret(UInt64, x), base = 16)
show_value(x) = "Unsupported"

function call(k, n, t1, v1, t2, v2, t3, v3)
    f = getfield(Base, Symbol(NAMES[k + 1]))
    # A tuple: an array would promote a Bool among Int64s.
    args = (value(t1, v1), value(t2, v2), value(t3, v3))[1:min(n, 3)]
    io = IOBuffer()
    # M4 doesn't divide floats with remainders yet (÷, rem, mod, fld, cld): Unsupported, by design.
    if length(args) == 2 && all(a -> a isa Number, args) && any(a -> a isa Float64, args) && NAMES[k + 1] in ("÷", "div", "%", "rem", "mod", "fld", "cld")
        return "Unsupported -"
    end
    result = try
        f === println ? println(io, args...) : f === print ? print(io, args...) : f(args...)
    catch e
        # `===` of any but two arguments is an ArgumentError, which M4 reports as unsupported.
        e isa DivideError ? :DivideError : e isa MethodError ? :MethodError : e isa InexactError ? :InexactError :
            e isa ArgumentError ? :Unsupported : rethrow()
    end
    printed = take!(io)
    # Which NaN a fold of three or more gives when NaNs meet isn't stable (LLVM may commute the
    # additions): `fnan` here and in the driver.
    shown = result isa Symbol ? string(result) : (length(args) >= 3 && result isa Float64 && isnan(result)) ? "fnan" : show_value(result)
    shown * " " * (isempty(printed) ? "-" : bytes2hex(printed))
end

text_of(t) = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))

# A program run in a fresh module, its `print` and `println` writing to a buffer: its outcome, then
# what it printed. An exception's name stands for it; Julia's own errors that M4 reports as
# unsupported (ArgumentError, a value of another type) are `Unsupported`.
function run(t)
    m = Module()
    io = IOBuffer()
    Core.eval(m, :(println(xs...) = Base.println($io, xs...)))
    Core.eval(m, :(print(xs...) = Base.print($io, xs...)))
    result = try
        include_string(m, text_of(t))
    catch e
        e = e isa LoadError ? e.error : e
        e isa Base.Meta.ParseError || (e isa ErrorException && startswith(e.msg, "syntax:")) ? :error :
        e isa DivideError ? :DivideError : e isa MethodError ? :MethodError :
        e isa UndefVarError ? :UndefVarError : e isa TypeError ? :TypeError :
        e isa StackOverflowError ? :StackOverflowError : e isa InexactError ? :InexactError :
        e isa ArgumentError ? :Unsupported : rethrow()
    end
    printed = take!(io)
    shown = result isa Symbol ? string(result) : show_value(result)
    shown * " " * (isempty(printed) ? "-" : bytes2hex(printed))
end

# A float literal's value: `f` and its bits in hex; `error` where Julia's parser refuses it; an integer as
# `show_value` gives it, and a Float32 literal, which M4 doesn't support yet, as `Unsupported`.
function floatlit(t)
    v = try
        include_string(Module(), text_of(t))
    catch e
        e = e isa LoadError ? e.error : e
        e isa Base.Meta.ParseError ? (return "error") : rethrow()
    end
    v isa Float64 ? "f" * string(reinterpret(UInt64, v), base = 16) : show_value(v)
end

const OPS = Dict(
    "call" => call,
    "floatlit" => floatlit,
    "run" => run,
)
