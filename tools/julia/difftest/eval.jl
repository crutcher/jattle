# Operations of eval's driver, for oracle.jl: Julia's builtins called by name on Int64, Bool and
# nothing, with what they print.

const NAMES = ["+", "-", "*", "÷", "div", "%", "rem", "mod", "fld", "cld", "&", "|", "⊻", "xor", "<<", ">>", ">>>", "==", "!=", "≠", "<", "<=", "≤", ">", ">=", "≥", "===", "≡", "!==", "≢", "!", "~", "println", "print", "/", "Float64", "Int64", "Bool", "^", "Char"]

value(tag, w) = tag == 0 ? reinterpret(Int64, UInt64(w)) : tag == 1 ? isodd(w) : tag == 3 ? reinterpret(Float64, UInt64(w)) : nothing

include(joinpath(@__DIR__, "programs.jl"))

# `Char` of anything but one `Int64`, `Bool` or `Float64` (#1643): Verne refuses it, since Julia's
# `MethodError` lists Base's constructors, one of them at a path in Julia's installation.
unsupported_char(f, args) = f === Char && !(length(args) == 1 && args[1] isa Union{Int64, Bool, Float64})

# `Float64`, `Int64` or `Bool` of more than one argument, one a number (#1649): Verne refuses it, since
# Julia's closest candidates then depend on which arguments meet which methods.
unsupported_conversion(f, args) = any(t -> f === t, (Float64, Int64, Bool)) && length(args) != 1 && any(a -> a isa Number, args)

function call(k, n, t1, v1, t2, v2, t3, v3)
    f = getfield(Base, Symbol(NAMES[k + 1]))
    # A tuple: an array would promote a Bool among Int64s.
    args = (value(t1, v1), value(t2, v2), value(t3, v3))[1:min(n, 3)]
    unsupported_power(f, args) && return "Unsupported -"
    unsupported_char(f, args) && return "Unsupported -"
    unsupported_conversion(f, args) && return "Unsupported -"
    io = IOBuffer()
    result = try
        f === println ? println(io, args...) : f === print ? print(io, args...) : f(args...)
    catch e
        # `===` of any but two arguments is an ArgumentError, which M4 reports as unsupported.
        e isa DivideError ? :DivideError : e isa MethodError ? :MethodError : e isa InexactError ? :InexactError :
            e isa DomainError ? :DomainError : e isa Base.InvalidCharError ? :InvalidCharError :
            e isa Base.CodePointError ? :CodePointError : e isa ArgumentError ? :Unsupported : rethrow()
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

# The float intrinsics (#1539), each called compiled from a closure (Julia's interpreter calls C for an
# intrinsic instead, with other NaNs), in the order of the driver's `intrinsic_name`.
f64(w) = reinterpret(Float64, UInt64(w))
const INTRINSICS = [
    (a, b, c) -> Core.Intrinsics.add_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.sub_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.mul_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.div_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.neg_float(f64(a)),
    (a, b, c) -> Core.Intrinsics.abs_float(f64(a)),
    (a, b, c) -> Core.Intrinsics.copysign_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.sqrt_llvm(f64(a)),
    (a, b, c) -> Core.Intrinsics.ceil_llvm(f64(a)),
    (a, b, c) -> Core.Intrinsics.floor_llvm(f64(a)),
    (a, b, c) -> Core.Intrinsics.trunc_llvm(f64(a)),
    (a, b, c) -> Core.Intrinsics.rint_llvm(f64(a)),
    (a, b, c) -> Core.Intrinsics.fma_float(f64(a), f64(b), f64(c)),
    (a, b, c) -> Core.Intrinsics.muladd_float(f64(a), f64(b), f64(c)),
    (a, b, c) -> Core.Intrinsics.fptosi(Int64, f64(a)),
    (a, b, c) -> Core.Intrinsics.sitofp(Float64, reinterpret(Int64, UInt64(a))),
    (a, b, c) -> Core.Intrinsics.bitcast(Int64, f64(a)),
    (a, b, c) -> Core.Intrinsics.bitcast(Float64, reinterpret(Int64, UInt64(a))),
    (a, b, c) -> Core.Intrinsics.have_fma(Float64),
    (a, b, c) -> Core.Intrinsics.eq_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.ne_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.lt_float(f64(a), f64(b)),
    (a, b, c) -> Core.Intrinsics.le_float(f64(a), f64(b)),
]
intr(k, a, b, c) = show_value(INTRINSICS[k + 1](a, b, c))

const OPS = Dict(
    "intr" => intr,
    "call" => call,
    "floatlit" => floatlit,
    "run" => run,
)
