# Operations of eval's driver, for oracle.jl: Julia's builtins called by name on Int64, Bool and
# nothing, with what they print.

const NAMES = ["+", "-", "*", "÷", "div", "%", "rem", "mod", "fld", "cld", "&", "|", "⊻", "xor", "<<", ">>", ">>>", "==", "!=", "≠", "<", "<=", "≤", ">", ">=", "≥", "===", "≡", "!==", "≢", "!", "~", "println", "print", "/", "Float64", "Int64", "Bool", "^"]

value(tag, w) = tag == 0 ? reinterpret(Int64, UInt64(w)) : tag == 1 ? isodd(w) : tag == 3 ? reinterpret(Float64, UInt64(w)) : nothing

include(joinpath(@__DIR__, "programs.jl"))

function call(k, n, t1, v1, t2, v2, t3, v3)
    f = getfield(Base, Symbol(NAMES[k + 1]))
    # A tuple: an array would promote a Bool among Int64s.
    args = (value(t1, v1), value(t2, v2), value(t3, v3))[1:min(n, 3)]
    unsupported_power(f, args) && return "Unsupported -"
    io = IOBuffer()
    result = try
        f === println ? println(io, args...) : f === print ? print(io, args...) : f(args...)
    catch e
        # `===` of any but two arguments is an ArgumentError, which M4 reports as unsupported.
        e isa DivideError ? :DivideError : e isa MethodError ? :MethodError : e isa InexactError ? :InexactError :
            e isa DomainError ? :DomainError : e isa ArgumentError ? :Unsupported : rethrow()
    end
    printed = take!(io)
    # Which NaN a fold of three or more gives when NaNs meet isn't stable (LLVM may commute the
    # additions): `fnan` here and in the driver.
    shown = result isa Symbol ? string(result) : (length(args) >= 3 && result isa Float64 && isnan(result)) ? "fnan" : show_value(result)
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
