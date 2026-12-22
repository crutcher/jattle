# What the drivers that run programs share, for oracle.jl's operation tables: a program's text from its
# hex, a value as the drivers write it, and a program run as `julia FILE` runs it.

show_value(x::Int64) = "i" * string(reinterpret(UInt64, x), base = 16)
show_value(x::Bool) = string(x)
show_value(::Nothing) = "nothing"
show_value(x::Float64) = "f" * string(reinterpret(UInt64, x), base = 16)
show_value(x::Tuple) = "t" * bytes2hex(codeunits(sprint(print, x)))
show_value(x::UnitRange{Int64}) = "r" * bytes2hex(codeunits(sprint(print, x)))
# A type (#655): `T` and how Julia shows it.
show_value(x::Type) = "T" * bytes2hex(codeunits(sprint(show, x)))
show_value(x) = "Unsupported"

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
        e isa BoundsError ? :BoundsError :
        e isa ArgumentError ? :Unsupported : e isa ErrorException ? :ErrorException : rethrow()
    end
    printed = take!(io)
    shown = result isa Symbol ? string(result) : show_value(result)
    shown * " " * (isempty(printed) ? "-" : bytes2hex(printed))
end
