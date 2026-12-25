# Loops that call: a random recursion (one or two calls of itself, a depth that shrinks, errors, a test on the way), and Base's functions.
r_(g, xs) = rand(g, xs); p_(g, x) = rand(g) < x
const CALLS4 = ("exp(%)", "log(abs(%) + 1.0)", "sqrt(abs(%))", "sin(%)", "cos(%)", "abs(%)^1.5", "tanh(%)", "atan(%)", "(%)^3", "min(%, 2.0)", "floor(%)", "exp2(%)", "cbrt(%)", "log(%)", "sqrt(%)")
"A float expression of the variables in `vs`."
function fx(g, vs, d)
    k = d <= 0 ? rand(g, 1:3) : rand(g, 1:12)
    k <= 2 ? r_(g, vs) : k == 3 ? r_(g, ("0.5", "1.25", "-2.0", "3.0")) : k <= 8 ? "($(fx(g, vs, d-1)) $(r_(g, ("+", "-", "*", "+", "*", "/"))) $(fx(g, vs, d-1)))" :
        k == 9 ? "($(cx(g, vs, d-1)) ? $(fx(g, vs, d-1)) : $(fx(g, vs, d-1)))" : replace(r_(g, p_(g, 0.9) ? CALLS4[1:13] : CALLS4), "%" => fx(g, vs, d-1))
end
cx(g, vs, d) = "$(fx(g, vs, d)) $(r_(g, ("<", ">", "<=")))" * " $(fx(g, vs, d-1))"
function recursion(g, name)
    vs = ["y"]; b = String["function $name(y::Float64, m::Int)"]
    p_(g, 0.15) && push!(b, "  y > 6.0 && throw(DomainError(y, \"y\"))")
    push!(b, "  m <= $(r_(g, 0:1)) && return $(fx(g, vs, 1))"); p_(g, 0.5) && push!(b, "  $(cx(g, vs, 1)) && return $(fx(g, vs, 1))")
    p_(g, 0.1) && push!(b, "  m == 5 && throw(ArgumentError(\"m\"))")
    call() = "$name($(fx(g, vs, 1)), m - $(r_(g, (1, 1, 2))))"
    k = rand(g, 1:6)
    if k == 1; push!(b, "  return $(call())")                                                        # all calls last: a loop
    elseif k == 2; push!(b, "  z = $(call())", "  z * y + 1.0")
    elseif k == 3; push!(b, "  $(call()) + $(call())")
    elseif k == 4; push!(b, "  z = $(call())", "  $(cx(g, ["y", "z"], 0)) ? z : $(call()) - z")
    elseif k == 5; push!(b, "  y > 0.3 ? 0.5 * $(call()) : $(call()) + y")
    else; push!(b, "  z = $(call())", "  z > 4.0 && throw(OverflowError(\"z\"))", "  w = $name(z * 0.5, m - 2)", "  z - w"); end
    join([b; "end"], "\n")
end
function randomloop(seed)
    g = Xoshiro(seed); name = "rec$seed"; rec = p_(g, 0.75); src = rec ? "global " * recursion(g, name) * "\n" : ""
    vs = ["a[i]", "x", "t"]; o = String[]
    call(ind) = rec ? "$name($(fx(g, vs, 1)), $(r_(g, ("mod(c[i], 7)", "mod(c[i], 9)", "4", "k", "mod(i, 5)"))))" : fx(g, vs, 3)
    for _ in 1:rand(g, 1:3)
        k = rand(g, 1:9)
        push!(o, k <= 2 ? "    s += $(call(""))" : k == 3 ? "    r[i] = $(call(""))" : k == 4 ? "    if $(cx(g, vs, 1))\n      s = s * 0.5 + $(call(""))\n    end" : k == 5 ? "    $(cx(g, vs, 1)) && break" :
            k == 6 ? "    r[i] = t\n    t = $(call(""))" : k == 7 ? "    for j in 1:mod(c[i], 4)\n      t += $(call(""))\n    end" : k == 8 ? "    a[i] > 8.9 && throw(ArgumentError(\"a\"))" : "    t = $(fx(g, vs, 2))")
    end
    any(l -> occursin(name, l), o) || rec && push!(o, "    s += $(call(""))")
    src *= "function (a, c, r, x, k)\n  s = 0.0; t = 1.0\n  for i in eachindex(a)\n$(join(o, "\n"))\n  end\n  (s, t)\nend"
    src, (n, v) -> mkargs(seed, n, v)
end
function mkargs(seed, n, v)
    g = Xoshiro(hash((seed, n, v))); m = v == 0 ? 1.0 : v == 1 ? 3.0 : 0.7
    a = [round(m * randn(g), digits=rand(g, 1:3)) for _ in 1:n]; v == 3 && n > 3 && (a[rand(g, 1:n)] = 9.0; a[rand(g, 1:n)] = NaN)
    (a, rand(g, 0:40, n), zeros(n), r_(g, (0.5, 1.5, -0.25)), r_(g, (3, 0, 6)))
end
