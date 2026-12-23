# Which world does a macro body run in? Each case is one top-level statement unless it says otherwise.
# Run under JuliaLowering (default) and, through flisp.jl, under flisp.
say(label, f) = println(rpad(label, 62), try string(f()) catch e
    while e isa LoadError; e = e.error; end
    occursin("MacroExpansionError", string(typeof(e))) && e.err !== nothing && (e = e.err)
    first(split(sprint(showerror, e), '\n'))[1:min(end, 70)] end)
st(ex) = () -> Core.eval(Main, ex)          # one top-level statement
inc(s) = () -> include_string(Main, s)      # a file's text

# A macro whose body calls a function
macro use1(); h1(); end
say("1 block: h1() = 1; @use1", inc("begin; h1() = 1; @use1; end"))
macro use2(); h2(); end
say("2 `;` on one line: h2() = 2; @use2", inc("h2() = 2; @use2"))
macro use3(); h3(); end
say("3 module body: each statement its own", inc("module M3; h3() = 3; macro use3(); h3(); end; const r = @use3; end; M3.r"))
macro use4(); h4(); end
say("4 block: @eval h4() = 4; @use4", inc("begin; @eval h4() = 4; @use4; end"))
say("5 block: macro m5 ... end; @m5", inc("begin; macro m5(); 5; end; @m5; end"))
# An earlier macro of the same statement defines it while expanding
macro def6(); Core.eval(__module__, :(h6() = 6)); nothing; end
macro use6(); h6(); end
say("6 block: @def6 (Core.eval in the body); @use6", inc("begin; @def6; @use6; end"))
macro def7(); @eval h7() = 7; nothing; end
macro use7(); h7(); end
say("7 block: @def7 (@eval in the body); @use7", inc("begin; @def7; @use7; end"))
say("7' the next statement: @use7", inc("@use7"))
# Inside one macro body
macro own8(); @eval h8() = 8; h8(); end
say("8 one body: @eval h8() = 8; h8()", inc("@own8"))
macro own9(); @eval h9() = 9; Base.invokelatest(h9); end
say("9 one body: @eval h9() = 9; invokelatest(h9)", inc("@own9"))
# The expansion's own code runs after, in the latest world
macro def10(); @eval h10() = 10; :(h10()); end
say("10 the expansion calls what the body defined", inc("@def10"))
# Values, not definitions: a global that already exists, a new one, a const, a heap object
v11 = 0
macro set11(); global v11 = 11; nothing; end
macro get11(); v11; end
say("11 block: assign an existing global; read it", inc("begin; @set11; @get11; end"))
macro set12(); Core.eval(Main, :(v12 = 12)); nothing; end
macro get12(); v12; end
say("12 block: make a new global; read it", inc("begin; @set12; @get12; end"))
const c13 = 0
macro set13(); Core.eval(Main, :(const c13 = 13)); nothing; end
macro get13(); c13; end
say("13 block: redefine a const (0 to 13); read it", inc("begin; @set13; @get13; end"))
say("13' the next statement reads it", inc("@get13"))
const r14 = Ref(0)
macro set14(); r14[] = 14; nothing; end
macro get14(); r14[]; end
say("14 block: change a heap object; read it", inc("begin; @set14; @get14; end"))
# A nested toplevel, and macroexpand
macro def15(); Core.eval(__module__, :(h15() = 15)); nothing; end
macro use15(); h15(); end
say("15 Expr(:toplevel, @def15, @use15)", st(Expr(:toplevel, :(@def15), :(@use15))))
macro def16(); Core.eval(__module__, :(h16() = 16)); nothing; end
macro use16(); h16(); end
say("16 block inside a nested toplevel in a block", st(Expr(:block, Expr(:toplevel, :(begin; @def16; @use16; end)))))
macro def17(); Core.eval(__module__, :(h17() = 17)); nothing; end
macro use17(); h17(); end
say("17 macroexpand of the block", () -> macroexpand(Main, :(begin; @def17; @use17; end)).args[end])
# A macro found by a computed name
macro def18(); Core.eval(__module__, :(h18() = 18)); nothing; end
macro use18(); h18(); end
say("18 a macro redefined by an earlier macro", inc("""
macro old18(); "old"; end
macro re18(); Core.eval(__module__, :(macro old18(); "new"; end)); nothing; end
begin; @re18; @old18; end
"""))
# The world numbers: does a body's world equal the counter when the statement began?
macro w19(); (Base.tls_world_age(), Base.get_world_counter()); end
macro bump19(); Core.eval(__module__, :(const $(gensym()) = 1)); nothing; end
say("19 two macros' worlds, a definition between them", () -> begin
    a, b = include_string(Main, "begin; local a = @w19; @bump19; (a, @w19); end")
    string("worlds equal: ", a[1] == b[1], "; counter moved: ", b[2] - a[2], "; first at counter: ", a[1] == a[2]) end)
