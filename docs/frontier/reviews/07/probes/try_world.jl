# A top-level `try` left by an exception runs its `catch`, and the rest of the statement, in the world the
# `try` was entered in: the definitions it made are gone until the next statement. No `eval` is needed.
say(x...) = println(x...)
const c = 1
try; global const c = 2; say("in the try: ", c); error("stop"); catch; say("const redefined in the try, read in the catch: ", c); end
say("the next statement: ", c)
f() = 1
try; global f() = 2; error("stop"); catch; say("a method: ", f()); end
say("the next statement: ", f())
try; global z = 1; error("stop"); catch; say("a new global: ", @isdefined(z) ? z : "not defined"); end
say("the next statement: ", z)
v = 1
try; global v = 2; error("stop"); catch; say("a global that existed: ", v); end
begin
    try; global const c = 3; error("stop"); catch; end
    say("after the try, in the same statement: ", c)
end
begin
    try; global const c = 4; catch; end
    say("the same when the try ends normally: ", c)
end
try
    try; global const c = 5; error("stop"); finally; say("a finally that an exception runs: ", c); end
catch; end
struct P; x::Int; end
p = P(1)
try; struct P; x::Int; y::Int; end; error("stop"); catch; say("a struct: P has ", fieldcount(P), " field(s)"); end
say("the next statement: ", fieldcount(P))
g(x::Int) = 1
e = try g("a") catch err; err end
g(x::String) = 2
say("an exception kept, shown after a method was added: ", split(sprint(showerror, e), '\n')[2][1:36])
