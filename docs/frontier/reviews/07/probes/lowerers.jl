# What JuliaLowering (1.14's default) and flisp's lowering do differently with the same code. Run it twice:
#   julia +1.14.0-rc1 --startup-file=no lowerers.jl
#   JULIA_USE_FLISP_LOWERING=1 julia +1.14.0-rc1 --startup-file=no lowerers.jl
function t(what, s)
    r = try repr(include_string(Main, s))
    catch e
        e = e isa LoadError ? e.error : e
        string(nameof(typeof(e)), ": ", replace(first(split(sprint(showerror, e), '\n')), r"^\w+Error: " => "", r" around string:\d+$" => ""))
    end
    println(rpad(what, 38), r)
end
println("-- which runs")
t("order in l(1) < l(2) < l(3)", "o = Int[]; l(x) = (push!(o, x); x); l(1) < l(2) < l(3); o")
t("(x, y) = (1, g()), g assigns x", "x7 = 0; g7() = (global x7 = 100; 2); function h7(); global x7; (x7, y) = (1, g7()); (x7, y); end; h7()")
t("the same with a captured local", "function k7(); local x; g() = (x = 100; 2); (x, y) = (1, g()); (x, y); end; k7()")
t("a bound's effects, with defaults", "e = Symbol[]; T14() = (push!(e, :T); Any); f14(a::S, b=1, c=2) where {S<:T14()} = 1; e")
println("-- macros without esc, at top level")
t("x = 1; ()->(x += 1), called twice", "macro b5(); quote; x5 = 1; f5 = () -> (x5 += 1); (f5(), f5()); end; end; @b5")
t("x += 1, x the macro module's", "module M6; x6 = 10; macro b6(); :(x6 += 1); end; end; M6.@b6")
println("-- accepted by one")
t("f(a) = (global a = 1; a)", "f8(a) = (global a = 1; a); f8(5)")
t("[f(_) for _ in r if c(_)]", "[identity(_) for _ in 1:3 if isodd(_)]")
t("f((x, x)) = x", "f10((x, x)) = x; f10((1, 2))")
t("for f() in r", "for f11() in 1:2; end; 1")
t("an inner method's bound from outside", "function f13(x::T) where T; g(y::U) where {U<:T} = (T, U); g(x); end; f13(1)")
t("a, b, c = 1, 2", "a, b, c = 1, 2")
println("-- candidates for bugs of JuliaLowering")
t("an argument named #self#", "f1(var\"#self#\") = var\"#self#\"; f1(3) === f1")
t("new(a; b=1)", "struct S2; a; b; S2(a) = new(a; b=1); end; S2(1)")
t("line nodes of a quoted loop's body", "[a.line for a in :(for i in 1:2\n    i\n\nend).args[2].args if a isa LineNumberNode]")
t("new(a) in S{T}, defined", "struct S4{T}; a::T; S4(a) = new(a); end; 1")
