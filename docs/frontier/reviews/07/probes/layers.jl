# Two expansions of macros from one module get layers with equal {mod, escaped}, but Julia keeps them
# apart: a layer is an identity (ScopeLayer is a mutable struct), not a value.
macro settmp(v); :(tmp = $(esc(v))); end
macro gettmp(); :(tmp); end
tmp = "global"
function f()
    @settmp 1
    @gettmp      # not @settmp's local: Main.tmp
end
function g()
    @settmp 1
    @settmp 2
    nothing
end
println(f())
println(g())
# The lowered code shows two distinct locals for the two @settmp expansions in g.
println(Base.code_lowered(g)[1].slotnames)
println(Base.code_lowered(f)[1].slotnames)
