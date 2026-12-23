# How a macro expansion's names are kept apart, and what of it a program can see.
# Run under JuliaLowering (default) and, through flisp.jl, under flisp.
err(e) = (while e isa LoadError; e = e.error; end; first(split(sprint(showerror, e), '\n'))[1:min(end, 90)])
say(label, f) = println(rpad(label, 58), try string(f()) catch e; err(e) end)
inc(s) = () -> include_string(Main, s)
# `names` reads bindings in the caller's world, so the second reading needs the latest one.
newnames(f) = (a = Set(names(Main; all=true)); f(); sort!(filter(n -> !(n in a), invokelatest(names, Main; all=true)); by=string))

macro tmp1(v); :(tmp = $(esc(v)); tmp); end
macro two(); :(x = 1; @tmp1(x + 1) + x); end                 # a macro inside a macro
macro undef_local(); :(let; local q; q; end); end
macro topset(); :(topv = 5); end                              # top level: an unescaped assignment
macro topglobal(); :(global topg = 6); end
macro topfun(); :(topf() = 7); end
macro topconst(); :(const topc = 8); end
macro topstruct(); :(struct TopS; a; end); end
macro escset(); esc(:(tope = 9)); end
macro readg(); :(readme); end
macro thrice(); quote; a = 1; $(esc(:(a = 2))); a; end; end

f() = (tmp = 10; r = @tmp1(tmp + 1); (tmp, r))
say("a macro's local and the caller's", f)
say("slot names", () -> Base.code_lowered(f)[1].slotnames)
g() = @two
say("a macro's expansion inside another's", g)
say("slot names", () -> Base.code_lowered(g)[1].slotnames)
h() = @undef_local
say("the name in an UndefVarError", h)
k() = (a = 0; r = @thrice; (a, r))
say("esc(a) and a in one quote", k)
say("Base.@locals after two expansions", inc("(() -> begin; @tmp1 1; @tmp1 2; Base.@locals(); end)()"))
say("top level: names made by `topv = 5`", () -> newnames(inc("@topset")))
say("top level: names made by `global topg = 6`", () -> newnames(inc("@topglobal")))
say("top level: names made by `topf() = 7`", () -> newnames(inc("@topfun")))
say("top level: names made by `const topc = 8`", () -> newnames(inc("@topconst")))
say("top level: names made by `struct TopS`", () -> newnames(inc("@topstruct")))
say("top level: names made by esc(tope = 9)", () -> newnames(inc("@escset")))

module Lib
    readme = "Lib's"
    macro readg(); :(readme); end
    macro setg(); :(global made = 1); end
    macro call(e); :(($(esc(e)), readme)); end
    macro modof(); __module__; end
    macro evals(); @eval evaluated_in = @__MODULE__; nothing; end
    macro wrap(); :(@inner); end
    macro inner(); :(readme); end
    macro wrapesc(); esc(:(@inner)); end
end
module App
    using ..Lib: @readg, @setg, @call, @modof, @evals, @wrap, @wrapesc
    macro inner(); :("App's inner"); end
    readme = "App's"
    const r1 = @readg
    const r2 = @call readme
    @setg
    const r3 = @modof
    @evals
    const r4 = @wrap
    const r5 = @wrapesc
end
say("another module: a free name in the quote", () -> App.r1)
say("another module: an escaped name beside it", () -> App.r2)
say("another module: `global made = 1` lands in", () -> (isdefined(App, :made), isdefined(Lib, :made)))
say("__module__", () -> App.r3)
say("@eval in a macro body evaluates in", () -> (isdefined(App, :evaluated_in), isdefined(Lib, :evaluated_in)))
say("a macro call in the quote, unescaped / escaped", () -> (App.r4, App.r5))
say("macroexpand prints", () -> string(Base.remove_linenums!(macroexpand(Main, :(@tmp1 1)))))
