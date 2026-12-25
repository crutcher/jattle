# The whole text of errors, with the hints that Base finds in a table of its own
S(x) = Symbol(x)
t001() = (f(x::T...) where T = T; (f(1, 2), try; f(); catch e; S(sprint(showerror, e)); end))
