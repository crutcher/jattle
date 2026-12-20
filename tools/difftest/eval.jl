# Operations of eval's driver, for oracle.jl: Julia's builtins called by name on Int64, Bool and
# nothing, with what they print.

const NAMES = ["+", "-", "*", "÷", "div", "%", "rem", "mod", "fld", "cld", "&", "|", "⊻", "xor", "<<", ">>", ">>>", "==", "!=", "≠", "<", "<=", "≤", ">", ">=", "≥", "===", "≡", "!==", "≢", "!", "~", "println", "print"]

value(tag, w) = tag == 0 ? reinterpret(Int64, UInt64(w)) : tag == 1 ? isodd(w) : nothing

show_value(x::Int64) = "i" * string(reinterpret(UInt64, x), base = 16)
show_value(x::Bool) = string(x)
show_value(::Nothing) = "nothing"
show_value(x) = "Unsupported"

function call(k, n, t1, v1, t2, v2, t3, v3)
    f = getfield(Base, Symbol(NAMES[k + 1]))
    # A tuple: an array would promote a Bool among Int64s.
    args = (value(t1, v1), value(t2, v2), value(t3, v3))[1:min(n, 3)]
    io = IOBuffer()
    result = try
        f === println ? println(io, args...) : f === print ? print(io, args...) : f(args...)
    catch e
        # `===` of any but two arguments is an ArgumentError, which M4 reports as unsupported.
        e isa DivideError ? :DivideError : e isa MethodError ? :MethodError : e isa ArgumentError ? :Unsupported : rethrow()
    end
    printed = take!(io)
    shown = result isa Symbol ? string(result) : show_value(result)
    shown * " " * (isempty(printed) ? "-" : bytes2hex(printed))
end

const OPS = Dict(
    "call" => call,
)
