# A macro that declares a global and assigns to it (Verne's #939), where it is used and how it is written.
say(label, s) = println(rpad(label, 62), try string(include_string(Main, s)) catch e
    while e isa LoadError; e = e.error; end
    first(split(sprint(showerror, e), '\n'))[1:min(end, 100)] end)
a1 = a2 = a3 = a4 = a5 = a6 = a7 = a8 = 0
macro two1(); quote; global a1; a1 = 1; end; end
say("1 `global a; a = 1` in a function", "f1() = @two1; f1(); a1")
macro two2(); quote; global a2; a2 = 1; end; end
say("2 the same at top level", "@two2; a2")
macro two3(); quote; global a3; a3 = 1; end; end
say("3 the same in a top-level `let`", "let; @two3; end; a3")
macro one4(); :(global a4 = 1); end
say("4 `global a = 1` in a function", "f4() = @one4; f4(); a4")
macro esc5(); esc(quote; global a5; a5 = 1; end); end
say("5 escaped, in a function", "f5() = @esc5; f5(); a5")
macro rd6(); quote; global a6; a6 + 1; end; end
say("6 `global a; a + 1` in a function", "f6() = @rd6; f6()")
macro asg7(); :(a7 = 1); end
say("7 undeclared `a = 1` in a function: a local, a stays", "f7() = @asg7; f7(); a7")
say("8 no macro: `global a; a = 1` in a function", "f8() = (global a8; a8 = 1); f8(); a8")
module Lib
    b = 0; c = 0
    macro two(); quote; global b; b = 1; end; end
    macro one(); :(global c = 1); end
end
b = c = -1
say("9 another module's macro, two parts, top level: (Main.b, Lib.b)", "Lib.@two; (b, Lib.b)")
say("10 another module's macro, one part: (Main.c, Lib.c)", "Lib.@one; (c, Lib.c)")
