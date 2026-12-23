# What a staged top level must keep of the old world, and where statements begin (reviews/07/README.md, sections 4 and 7).
# Run with `julia +1.14.0-rc1 --startup-file=no old_worlds.jl`, and through flisp.jl for flisp.

# 1. A `catch` is in the world its `try` began in only until the next `latestworld`, and lowering puts one before a
#    global assignment, a definition and a closure.
f() = 1; v = 0
try; global f() = 2; error("stop"); catch; print("1. in the catch f() is ", f()); global v = 5; println("; after a global assignment there, ", f()); end

# 2. A bare `global d` is a global already, so its value has no world; a name first assigned in the `try` has none yet.
global d
try; global d = 1; global e = 1; error("stop"); catch; println("2. declared before the try: ", d, "; not declared: ", @isdefined(e)); end

# 3. An empty comprehension's element type is inferred in the caller's world, so a `catch` shows an old one.
h(x) = 1
k() = [h(x) for x in Int[]]
try; global h(x) = 1.5; error("stop"); catch; print("3. in the catch: ", typeof(k())); end
println("; in the next statement: ", typeof(k()))

# 4. An old type's constructor makes the old type.
struct P; x::Int; end
Q = P
struct P; x::Float64; end
q = Q(1)
println("4. typeof(q) is the new P: ", typeof(q) === P, ", the old one: ", typeof(q) === Q, "; q.x = ", q.x)

# 5. A type is marked as old only if the newest type *under it* that its name holds is another one.
abstract type A end
OldA = A
struct A <: OldA end
println("5. A rebound to a subtype of itself: ", OldA)

# 6. What an expansion returns as `toplevel` is statements, each in its own world; as `block`, one statement.
macro use1(); g1(); end
macro as_toplevel(); esc(Expr(:toplevel, :(g1() = 42), :(println("6. toplevel: ", @use1)))); end
@as_toplevel
macro use2(); g2(); end
macro as_block(); esc(Expr(:block, :(g2() = 42), :(println("6. block: ", @use2)))); end
try; Core.eval(Main, :(@as_block)); catch err; err isa LoadError && (global err = err.error); println("6. block: ", typeof(err)); end

# 7. Which unescaped `f() = 1` in a macro makes the plain name: only a definition that is the whole expansion.
macro whole(); :(w1() = 1); end
macro in_block(); quote; w2() = 1; end; end
macro in_toplevel(); Expr(:toplevel, :(w3() = 1)); end
@whole
@in_block
@in_toplevel
println("7. whole: ", @isdefined(w1), "; in a quote's block: ", @isdefined(w2), "; in a toplevel: ", @isdefined(w3))
