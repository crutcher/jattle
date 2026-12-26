# Claim 2: which printing calls reach alignment(io, ::Real), and so PCRE2?
# Count calls by redefining the three regex-using alignment methods (Real, Complex, Rational,
# base/show.jl:3213-3229) with Base's own bodies plus a counter.
const N = Ref(0)
@eval Base function alignment(io::IO, x::Real)
    $N[] += 1
    s = sprint(show, x, context=nocolor(io), sizehint=0)
    m = match(r"^(.*?)((?:(?:[\.eE]|(?<=\d)[fF]).*)?)$", s)
    m === nothing ? (textwidth(s), 0) : (textwidth(m.captures[1]), textwidth(m.captures[2]))
end
@eval Base function alignment(io::IO, x::Complex)
    $N[] += 1
    s = sprint(show, x, context=nocolor(io), sizehint=0)
    m = match(r"^(.*[^ef][\+\-])(.*)$", s)
    m === nothing ? (textwidth(s), 0) : (textwidth(m.captures[1]), textwidth(m.captures[2]))
end
@eval Base function alignment(io::IO, x::Rational)
    $N[] += 1
    s = sprint(show, x, context=nocolor(io), sizehint=0)
    m = match(r"^(.*?/)(/.*)$", s)
    m === nothing ? (textwidth(s), 0) : (textwidth(m.captures[1]), textwidth(m.captures[2]))
end
v = [1.5, 22.25]; m = [1.0 2.5; 30.0 4.0]; t = (1.5, 2.5); d = Dict(:a => 1.5)
struct P; x::Vector{Float64}; end
cases = [
    "println(v)"                       => () -> println(devnull, v),
    "print(v)"                         => () -> print(devnull, v),
    "show(io, v)"                      => () -> show(devnull, v),
    "string(v)"                        => () -> string(v),
    "repr(v)"                          => () -> repr(v),
    "\"\$v\" interpolation"            => () -> "$v",
    "println(m)"                       => () -> println(devnull, m),
    "show(io, MIME text/plain, v)"     => () -> show(devnull, MIME"text/plain"(), v),
    "show(io, MIME text/plain, m)"     => () -> show(devnull, MIME"text/plain"(), m),
    "repr(MIME text/plain, v)"         => () -> repr(MIME"text/plain"(), v),
    "display(v) (TextDisplay)"         => () -> display(TextDisplay(devnull), v),
    "@show v"                          => () -> redirect_stdout(devnull) do; @show v; end,
    "println(t) tuple"                 => () -> println(devnull, t),
    "println(d) Dict"                  => () -> println(devnull, d),
    "show(io, MIME text/plain, d)"     => () -> show(devnull, MIME"text/plain"(), d),
    "println(P(v)) struct field"       => () -> println(devnull, P(v)),
    "show(io, MIME text/plain, P(v))"  => () -> show(devnull, MIME"text/plain"(), P(v)),
    "show(io, MIME text/plain, 1.5)"   => () -> show(devnull, MIME"text/plain"(), 1.5),
    "show(io, MIME text/plain, 1:3)"   => () -> show(devnull, MIME"text/plain"(), 1:3),
    "show(io, MIME text/plain, [1,2])" => () -> show(devnull, MIME"text/plain"(), [1, 2]),
    "show(io, MIME text/plain, 0.0:0.5:1.0)" => () -> show(devnull, MIME"text/plain"(), 0.0:0.5:1.0),
    "show(io, MIME text/plain, [1//2])" => () -> show(devnull, MIME"text/plain"(), [1//2]),
    "show(io, MIME text/plain, [1+2im])" => () -> show(devnull, MIME"text/plain"(), [1+2im]),
    "show(io, MIME text/plain, [true])" => () -> show(devnull, MIME"text/plain"(), [true]),
    "show(io, MIME text/plain, [1.5f0])" => () -> show(devnull, MIME"text/plain"(), [1.5f0]),
    "show(io, MIME text/plain, Any[1.5, :a])" => () -> show(devnull, MIME"text/plain"(), Any[1.5, :a]),
    "show(io, MIME text/plain, [1.5 => 2])" => () -> show(devnull, MIME"text/plain"(), [1.5 => 2]),
    "println([1//2])"                  => () -> println(devnull, [1//2]),
]
for (name, f) in cases
    N[] = 0; f(); println(rpad(name, 42), N[])
end
