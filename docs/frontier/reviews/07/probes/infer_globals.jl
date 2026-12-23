# What inference may know of a global, by the kind of its binding, in the world of the call: the element type
# of an empty comprehension over it. One top-level statement each, unless it says otherwise.
p(label, v) = println(rpad(label, 60), typeof(v))
k1 = 1
p("k = 1", [x + k1 for x in Int[]])
const k2 = 1
p("const k = 1", [x + k2 for x in Int[]])
global k3::Int = 1
p("global k::Int = 1", [x + k3 for x in Int[]])
k4 = 1; k4 = 1.5
p("k = 1; k = 1.5", [x + k4 for x in Int[]])
f5(x) = x + 1
p("a function's name", [f5(x) for x in Int[]])
f6 = x -> x + 1
p("a non-const global that holds a function", [f6(x) for x in Int[]])
struct S7; a::Int; end
p("a struct's name", [S7(x) for x in Int[]])
T8 = Float64
p("a non-const global that holds a type", [T8(x) for x in Int[]])
begin
    const k9 = 1
    p("const k = 1, then the comprehension in one block", [x + k9 for x in Int[]])
end
const k10 = 1
g10() = [x + k10 for x in Int[]]
p("const k = 1, read in a function", g10())
const k10 = 1.5
p("the same function after const k = 1.5", g10())
begin
    const k11 = 1
    a = [x + k11 for x in Int[]]
    const k11 = 1.5
    p("const redefined within the block: before", a)
    p("const redefined within the block: after", [x + k11 for x in Int[]])
end
begin
    const k12 = 1
    h12() = [x + k12 for x in Int[]]
    Core.declare_const(Main, :k12, 1.5)     # no latestworld follows
    p("declare_const without latestworld: the old world's", h12())
end
p("the next statement", h12())
let c = 1
    p("a local, captured", [x + c for x in Int[]])
end
let c = 1
    c = 2
    p("a local, captured and reassigned", [x + c for x in Int[]])
end
begin
    global k13 = 1
    p("global k = 1 in the same block", [x + k13 for x in Int[]])
end
k14 = 1
try Core.eval(Main, :(const k14 = 2)) catch e; println("k = 1, then const k = 2: ", sprint(showerror, e)) end
