# `@top begin ... end` stands for what `eval` does with each statement in turn, and gives the value of the last. rc1's lowerer runs beforehand, so the
# program's code holds a `CodeInfo` for each statement, and hands it to `jl_eval_thunk`.
#
# Not here: `module ... end`, which is no thunk, and `@enum` and what else asks for the lowerer again while it runs.
macro top(block)
    steps = Any[]
    function step(x)
        x isa LineNumberNode && return
        x isa Expr && x.head in (:toplevel, :block) && return foreach(step, x.args)
        x isa Expr && x.head === :$ && (x = Core.eval(__module__, x.args[1]))       # a statement that's computed
        y = Meta.lower(__module__, x)
        y isa Expr && y.head === :toplevel && return foreach(step, y.args)
        y isa Symbol && (y = Meta.lower(__module__, :(Core.getglobal($__module__, $(QuoteNode(y))))))      # a statement that's only a name
        push!(steps, :(ccall(:jl_eval_thunk, Any, (Any, Any, Cint), $__module__, $(QuoteNode(y.args[1])), 1)))
    end
    step(block)
    esc(Expr(:block, steps...))
end
says(f, message) = try f(); false catch e; e isa ErrorException && e.msg == message end
fails(f, T) = try f(); false catch e; e isa T end

# What the programs of others brought up (docs/frontier/rfc02/yardstick/LOG.md): three mistakes, and around them.
told(f) = try; f(); "nothing"; catch e; e isa TypeError ? (e.func, e.context, e.expected === Type, e.got) : e isa UndefVarError ? (e.var, typeof(e.world), e.scope) : typeof(e) end
bad = 3

# a field whose type is no type
t001() = told(() -> @top struct A001; a::bad; end)
t002() = told(() -> @top struct A002; a::Int; b::"x"; end) == (:A002, "type definition", true, "x")
t003() = told(() -> @top mutable struct A003{T}; a::T; b::1.5; end)
t004() = told(() -> @top struct A004; a::Vector{A004}; b::bad; end)
# all are worked out before one is looked at
t005() = told(() -> @top struct A005; a::bad; b::Vector{Int,Int,Int}; end)
t006() = told(() -> @top struct A006; a::Union{Int,bad}; end)
function t007()
    @top begin
        struct A007; a::Union{Nothing,A007}; b::Int; end
        (fieldtype(A007, 1) == Union{Nothing,A007}, A007(nothing, 2).b)
    end
end
function t008()
    @top begin
        struct A008{T,N}; a::Union{Nothing,A008{T,1}}; end
        fieldtype(A008{Int,2}, 1) == Union{Nothing,A008{Int,1}}
    end
end

# a statement that is only `nothing`
function t011()
    @top begin
        b011 = begin end
        b011
    end
end
function t012()
    @top begin
        let x = begin end, y = 5, z = 4
            (x, z)
        end
    end
end
t013() = @top(println(begin end, " ", if false 1 end))
function t014()
    @top begin
        c014 = if bad == 4 1 end
        d014 = (c014 === nothing ? 5 : 6)
        d014
    end
end

# what an `UndefVarError` holds
t021() = told(() -> nowhere_at_all)
t022() = told(() -> @top nowhere_022 + 1)
t023() = told(() -> (local x; bad == 4 && (x = 1); x))
t024() = try; nowhere_024; catch e; e.world isa UInt && fieldtype(UndefVarError, :world) === typeof(e.world) end
t025() = try; nowhere_025; catch e; showerror(stdout, e) end
t026() = try; (local y; bad == 4 && (y = 1); y); catch e; showerror(stdout, e) end
