# Use the same count and inputs as src/main.rt. Specialise on the callee and arity.
using Base: blackbox
const COUNT = 1_000_000

word(x) = unsigned(Int(x))
word(x::Tuple) = unsigned(x[1] ⊻ x[2])

function measure(trial, name, f::F, x, y::T=nothing) where {F,T}
    start = time_ns()
    v = UInt(0)
    for _ in 1:COUNT
        result = isnothing(y) ? f(blackbox(x)) : f(blackbox(x), blackbox(y))
        v = blackbox(word(result))
    end
    elapsed = time_ns() - start
    println("julia $name $trial $COUNT $elapsed $v")
end

function run_calls()
    x = -4_231_415_926_535_898_120
    y = 2_718_281_828_459_045_232
    for trial in 0:5
        measure(trial, "_gcd", Base._gcd, x, y)
        measure(trial, "gcd", gcd, x, y)
        measure(trial, "lcm", lcm, -1_234_567_890, 987_654_321)
        measure(trial, "mod", mod, x, 97)
        measure(trial, "rem", rem, x, 97)
        measure(trial, "div", div, x, 97)
        measure(trial, "fld", fld, x, 97)
        measure(trial, "cld", cld, x, 97)
        measure(trial, "flipsign", flipsign, y, x)
        measure(trial, "copysign", copysign, x, y)
        measure(trial, "abs", abs, x)
        measure(trial, "iseven", iseven, x)
        measure(trial, "isodd", isodd, x)
        measure(trial, "trailing_zeros", trailing_zeros, x)
        measure(trial, "divrem", divrem, x, 97)
    end
end

run_calls()
