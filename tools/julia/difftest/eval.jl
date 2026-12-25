# Operations of eval's driver, for oracle.jl: Julia's builtins called by name on Int64, Bool, Float64,
# integers of other widths and nothing, with what they print.

# The names eval's driver calls, by index: `builtins.tsv`'s rows flagged `fuzz`, in table order (#1766), the
# same rows the driver's generated `names.rt` lists.
const NAMES = let root = dirname(dirname(dirname(@__DIR__))),
        eval_dir = readchomp(`bun $(joinpath(root, "tools", "typescript", "src", "crate_dirs.ts")) eval`),
        rows = split.(readlines(joinpath(root, eval_dir, "builtins.tsv"))[2:end], '\t')
    [String(r[2]) for r in rows if length(r) == 8 && "fuzz" in split(r[8], ',')]
end

# Tags 4 to 12 are integers of other widths (#1645), as the driver's `value` makes them.
const WIDE = (UInt8, Int8, UInt16, Int16, UInt32, Int32, UInt64)
value(tag, w) = tag == 0 ? reinterpret(Int64, UInt64(w)) : tag == 1 ? isodd(w) : tag == 3 ? reinterpret(Float64, UInt64(w)) :
    4 <= tag <= 10 ? UInt64(w) % WIDE[tag - 3] : tag == 11 ? Int128(reinterpret(Int64, UInt64(w))) :
    tag == 12 ? (UInt128(w) << 64) | UInt128(w) : nothing

include(joinpath(@__DIR__, "programs.jl"))

# An integer of another width than `Int64`'s (#1645), and one that no `Int64` holds. Verne refuses: one with
# a float, unless each such integer fits an `Int64`; `/` of two integers, unless both do at their promoted type; `Float64` of one that doesn't;
# and `^` of one, with any number. A fold of three (`+`, `*`, `&`, `|`, `xor`, `⊻`) refuses where a step does.
const OTHER_WIDTH = Union{UInt8, Int8, UInt16, Int16, UInt32, Int32, UInt64, Int128, UInt128}
nofit(x) = x isa OTHER_WIDTH && !(typemin(Int64) <= x <= typemax(Int64))
const NOT_ARITH = (===, !==, println, print, Char, Float64, Int64, Bool, ^)
function refused_pair(f, x, y)
    any(g -> f === g, NOT_ARITH) && return f === (^) && x isa Number && y isa Number && (x isa OTHER_WIDTH || y isa OTHER_WIDTH)
    (x isa Float64 || y isa Float64) && (nofit(x) || nofit(y)) && return true
    f === (/) && x isa Integer && y isa Integer && (x isa OTHER_WIDTH || y isa OTHER_WIDTH) || return false
    # `/` divides at the promoted type: Verne has it where an `Int64` holds both words' values there.
    T = promote_type(typeof(x), typeof(y))
    out64(v) = !(typemin(Int64) <= v <= typemax(Int64))
    out64(x % T) || out64(y % T)
end
const NARY = (+, *, &, |, xor)
function unsupported_width(f, args)
    length(args) == 1 && return f === Float64 && nofit(args[1])
    length(args) == 2 && return refused_pair(f, args...)
    if length(args) == 3 && any(g -> f === g, NARY)
        refused_pair(f, args[1], args[2]) && return true
        r = try f(args[1], args[2]) catch; return false end
        return refused_pair(f, r, args[3])
    end
    false
end

# `codeunit` and `codepoint` of anything but a string and an index, or a character, which the driver's
# values never are; an integer type's constructor (#1645) of anything but one integer (a float isn't supported
# yet, #1868, and Julia's `MethodError` for the rest lists Base's constructors, as `Char`'s does).
unsupported_widths(f, args) = f === codeunit || f === codepoint ||
    (any(t -> f === t, Base.uniontypes(OTHER_WIDTH)) && !(length(args) == 1 && args[1] isa Integer))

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
    unsupported_width(f, args) && return "Unsupported -"
    unsupported_widths(f, args) && return "Unsupported -"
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

# String builtins (#2120), called on `String`, `Char` and `Int64` values, in the order of the driver's
# `str_name`. Append only, so that two layers' additions merge.
const STR_NAMES = ["length", "ncodeunits", "codeunit", "getindex", "iterate", "thisind", "nextind", "lastindex",
    "firstindex", "*", "==", "isless", "<", "isequal", "string", "repr", "print", "println",
    "prevind", "isvalid"]

# A string call's argument, as the driver's `str_arg` reads it: the first hex digit is its kind, and the rest
# its payload: `1` an `Int64` (16 digits), `2` a `String` (hex pairs), `3` a `Char` (Julia's word, 8 digits).
function str_arg(a)
    h = string(a, base = 16)
    t, p = h[1], h[2:end]
    t == '1' && return reinterpret(Int64, parse(UInt64, p, base = 16))
    t == '2' && return String(hex2bytes(isodd(length(p)) ? p[1:end-1] : p))
    t == '3' && return reinterpret(Char, parse(UInt32, p, base = 16))
    nothing
end

# Julia's exceptions that Verne's string builtins name; any other is refused there (`Unsupported`): an
# `ArgumentError`, or a `MethodError` whose closest candidates list Base's methods, which Verne doesn't model
# for strings.
const STR_ERRORS = (StringIndexError = :StringIndexError, BoundsError = :BoundsError,
    InvalidCharError = :InvalidCharError, InexactError = :InexactError, MethodError = :MethodError)

function str(k, n, a1, a2, a3)
    f = getfield(Base, Symbol(STR_NAMES[k + 1]))
    args = (str_arg(a1), str_arg(a2), str_arg(a3))[1:min(n, 3)]
    io = IOBuffer()
    threw = false
    result = try
        f === println ? println(io, args...) : f === print ? print(io, args...) : f(args...)
    catch e
        threw = true
        name = nameof(typeof(e))
        haskey(STR_ERRORS, name) ? STR_ERRORS[name] : :Unsupported
    end
    printed = take!(io)
    shown = threw ? string(result) : show_value(result)
    shown * " " * (isempty(printed) ? "-" : bytes2hex(printed))
end

const OPS = Dict(
    "intr" => intr,
    "call" => call,
    "str" => str,
    "floatlit" => floatlit,
    "run" => run,
)
