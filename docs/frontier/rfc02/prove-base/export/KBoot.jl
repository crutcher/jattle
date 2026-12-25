# A kernel that runs lowered Julia as data, one step at a time, on an explicit stack of frames. Grown from the clean-sheet
# team's kernel.jl: worlds, top-level definitions, C calls one by one (not whole methods), and a log of what the host lends.
module KBoot
struct Code; ci::Core.CodeInfo; nargs::Int; isva::Bool; sp::Core.SimpleVector; m::Union{Method,Nothing}; end
mutable struct Frame
    c::Code; pc::Int; slots::Vector{Any}; ssa::Vector{Any}; handlers::Vector{Tuple{Int,Int,Any}}; excs::Vector{Any}; world::UInt; onret::Any
end
struct Undef end
const U = Undef()
mutable struct State; frames::Vector{Frame}; done::Bool; failed::Bool; val::Any; scope::Any; steps::Int; end
const forms=Dict{Any,Int}(); const prims=Dict{Any,Int}(); const cc=Dict{Any,Int}(); const leaves=Dict{Any,Int}(); const usedmeths=Set{Method}()
const HOOK=Ref{Any}((f,args,r)->nothing)   # what a primitive answered: export.jl listens
const total=Ref(0); const FRONT=Ref(false); const INFER=Ref(false); const PERM=Ref(false); const persteps=IdDict{Any,Int}(); const percalls=IdDict{Any,Int}(); const leaks=IdDict{Any,Int}(); const inferred=Any[]
const queries=IdDict{Any,Any}(); const maxdepth=Ref(0); const trace=Ref(false)
bump(d,@nospecialize(k))=(d[k]=get(d,k,0)+1; nothing)
const cache=Dict{UInt,IdDict{Any,Code}}()
function lookup(@nospecialize(f), args::Vector{Any}, w::UInt)
    tt = Tuple{Core.Typeof(f), Any[Core.Typeof(a) for a in args]...}
    c=get!(IdDict{Any,Code},cache,w); r=get(c,tt,nothing); r===nothing || return r::Code
    mt = which_(tt,w)
    haskey(queries,tt) || (queries[tt] = mt===nothing ? nothing : mt.method)
    mt === nothing && throw(MethodError(f, (args...,), w))
    c[tt]=code(mt.method, mt.spec_types, mt.sparams, w)
end
function which_(@nospecialize(tt),w::UInt)
    a=Ref{UInt}(0); b=Ref{UInt}(typemax(UInt))
    r=ccall(:jl_gf_invoke_lookup_worlds,Any,(Any,Any,Csize_t,Ptr{Csize_t},Ptr{Csize_t}),tt,nothing,w,a,b)
    r===nothing ? nothing : r::Core.MethodMatch
end
function code(m, @nospecialize(st), sp, w)
    ci = if isdefined(m,:generator)
        bump(leaves,:generated); mi = Base.specialize_method(m, st, sp); g = Core.Compiler.get_staged(mi, w)
        g===nothing ? (isdefined(m,:source) ? Base.uncompressed_ir(m) : Base.invokelatest(m.generator, w, m, sp..., (st::DataType).parameters...)) : g   # the generator's own error
    else Base.uncompressed_ir(m) end
    push!(usedmeths,m); Code(ci, Int(m.nargs), m.isva, sp, m)
end
function frame(c::Code, @nospecialize(f), args::Vector{Any}, w::UInt, @nospecialize(onret=nothing))
    s = Any[U for _ in 1:length(c.ci.slotnames)]; s[1]=f
    if c.isva
        for i in 2:c.nargs-1; s[i]=args[i-1]; end; s[c.nargs]=(args[c.nargs-1:end]...,)
    else for i in 2:c.nargs; s[i]=args[i-1]; end end
    Frame(c,1,s,Any[U for _ in 1:length(c.ci.code)],[],[],w,onret)
end
inw(w::UInt,@nospecialize(f),@nospecialize(args...)) = Core._call_in_world(w,f,args...)
glob(fr,m,n)=(isconst(m,n) && isdefinedglobal(m,n) && m!==Main) ? getglobal(m,n) : inw(fr.world,getglobal,m,n)
ev(fr::Frame,@nospecialize(x)) =
    x isa Core.SSAValue ? fr.ssa[x.id] :
    x isa Core.SlotNumber ? (v=fr.slots[x.id]; v===U ? throw(UndefVarError(fr.c.ci.slotnames[x.id],:local)) : v) :
    x isa Core.Argument ? fr.slots[x.n] :
    x isa GlobalRef ? glob(fr,x.mod,x.name) : x isa QuoteNode ? x.value :
    x isa Expr ? evx(fr,x) : x
sparam(fr,i)=(v=fr.c.sp[i]; v isa TypeVar ? throw(UndefVarError(v.name,:static_parameter)) : v)
function evx(fr,x)
    h=x.head
    h===:static_parameter ? sparam(fr,x.args[1]) : h===:boundscheck ? true : h===:the_exception ? fr.excs[end] :
    h===:isdefined ? (y=x.args[1]; y isa Core.SlotNumber ? fr.slots[y.id]!==U : y isa GlobalRef ? inw(fr.world,isdefinedglobal,y.mod,y.name) : y isa Expr ? !(fr.c.sp[y.args[1]] isa TypeVar) : isdefined(Main,y)) :
    h===:copyast ? copy(ev(fr,x.args[1])) : error("form ",h)
end
function put!(fr,@nospecialize(v))
    s=fr.c.ci.code[fr.pc]; s isa Expr && s.head===:(=) && (fr.slots[s.args[1].id]=v); fr.ssa[fr.pc]=v; fr.pc+=1; nothing
end
function ret!(st,@nospecialize(v))
    fr=pop!(st.frames)
    fr.onret===nothing || return fr.onret(st,v)
    isempty(st.frames) ? (st.done=true; st.val=v) : put!(st.frames[end],v); nothing
end
function raise!(st,@nospecialize(e))
    trace[] && println(stderr,"raise ",typeof(e)," in ",st.frames[end].c.m)
    while !isempty(st.frames)
        fr=st.frames[end]
        if !isempty(fr.handlers)
            (to,h,sc)=pop!(fr.handlers); resize!(fr.excs,h); push!(fr.excs,e); fr.pc=to; st.scope=sc; return
        end
        pop!(st.frames)
    end
    st.done=true; st.failed=true; st.val=e; nothing
end
# splat: tuples and vectors at once, anything else by `iterate`, as data
function splat!(st,fr,@nospecialize(iter),@nospecialize(f),todo::Vector{Any},as::Vector{Any})
    while !isempty(todo)
        a=popfirst!(todo)
        if a isa Union{Tuple,Core.SimpleVector,NamedTuple} || (a isa Vector); for i in 1:length(a); push!(as,a[i]); end; continue; end
        function next(st,r)
            r===nothing && return splat!(st,fr,iter,f,todo,as)
            push!(as,r[1]); enterwith!(st,fr,iter,Any[a,r[2]],next)
        end
        return enterwith!(st,fr,iter,Any[a],next)
    end
    call!(st,fr,f,as,fr.world)
end
enterwith!(st,fr,@nospecialize(f),args,next)=(push!(st.frames,frame(lookup(f,args,fr.world),f,args,fr.world,next)); nothing)
const wrappers=Dict{Any,Any}()
inst(fr,@nospecialize(t))= fr.c.m===nothing || isempty(fr.c.sp) ? t : (t isa Type || t isa TypeVar) ? ccall(:jl_instantiate_type_in_env,Any,(Any,Any,Ptr{Any}),t,fr.c.m.sig,fr.c.sp) : t
tyev(fr,@nospecialize(t)) = inst(fr, t isa Union{Expr,GlobalRef,QuoteNode,Core.SSAValue} ? ev(fr,t) : t)
function ccname(fr,@nospecialize(x))
    x isa QuoteNode && (x=x.value)
    if x isa Expr && x.head===:tuple; return Tuple(Any[(y=a isa QuoteNode ? a.value : a isa Union{Expr,GlobalRef,Core.SSAValue,Core.SlotNumber} ? ev(fr,a) : a) for a in x.args]); end
    x isa Union{Expr,GlobalRef,Core.SSAValue,Core.SlotNumber,Core.Argument} ? ev(fr,x) : x
end
function fcall!(st,fr,s::Expr)
    nm=ccname(fr,s.args[1]); rt=tyev(fr,s.args[2]); at=s.args[3]; at isa Core.SimpleVector || (at=ev(fr,at)); at=Core.svec(Any[tyev(fr,t) for t in at]...)
    n=length(at); args=Any[ev(fr,a) for a in s.args[6:5+n]]; roots=Any[ev(fr,a) for a in s.args[6+n:end]]
    isptr = nm isa Ptr; nm in (:jl_object_id,:jl_value_ptr) && bump(leaks,(nm,fr.c.m)); bump(cc, isptr ? :pointer : nm isa Tuple ? Symbol(nm[1]) : nm)
    key=(isptr ? Ptr : nm,rt,at,s.args[4],s.args[5])
    w=get!(wrappers,key) do
        as=[Symbol(:a,i) for i in 1:n]; tn=isptr ? :fp : nm isa Tuple ? Expr(:tuple,map(z->z isa Symbol ? QuoteNode(z) : z isa String ? z : z,nm)...) : nm isa Symbol ? QuoteNode(nm) : nm
        ts=Any[Core.Typeof(a) for a in args]
        Core.eval(KBoot, Expr(:function, Expr(:tuple,:fp,as...), Expr(:block, Expr(:foreigncall,tn,rt,at,s.args[4],s.args[5],as...))))
    end
    r = GC.@preserve roots args Base.invokelatest(w, isptr ? nm : nothing, args...)
    put!(fr,r)
end
const fast=Set{Any}([Core.getfield,Core.tuple,Core.:(===),Core.isa,Core.typeof,Core.svec,Core.apply_type,Core.ifelse,Core.setfield!,Core.memoryrefget,Core.memoryrefset!,Core.memoryrefnew,Core.nfields,Core.sizeof,Core.fieldtype,Core.isdefined,Core.throw,Core.typeassert,Core.memoryrefoffset,Core.memorynew,Core.arraysize])
function call!(st,fr,@nospecialize(f),args::Vector{Any},w::UInt)
    while true
        if f===Core._apply_iterate; bump(prims,f); return splat!(st,fr,args[1],args[2],args[3:end],Any[])
        elseif f===Core._call_latest || f===Core.invokelatest; bump(prims,f); f=args[1]; args=args[2:end]; w=Base.get_world_counter(); continue
        elseif f===Core.current_scope; bump(prims,f); return put!(fr,st.scope)
        elseif f===Core.invoke
            bump(prims,f); g=args[1]; t=args[2]; as=args[3:end]
            if t isa Type; tt=Tuple{Core.Typeof(g),t.parameters...}; mt=which_(tt,w); m=mt.method
            elseif t isa Method; m=t
            else return put!(fr,Core.invoke(g,t,as...)) end
            at=Tuple{Core.Typeof(g),Any[Core.Typeof(a) for a in as]...}
            (_,sp)=ccall(:jl_type_intersection_with_env,Any,(Any,Any),at,m.sig)::Core.SimpleVector
            push!(st.frames,frame(code(m,at,sp,w),g,as,w)); return nothing
        elseif f isa Core.IntrinsicFunction
            bump(prims,f)
            f===Core.Intrinsics.bitcast && args[2] isa Ptr && !(args[1]<:Ptr) && bump(leaks,(:ptr2int,fr.c.m))
            f===Core.Intrinsics.llvmcall && return put!(fr,Base.invokelatest(Core.eval(KBoot,Expr(:function,Expr(:tuple,[Symbol(:a,i) for i in 1:length(args)-3]...),Expr(:call,GlobalRef(Core.Intrinsics,:llvmcall),args[1:3]...,[Symbol(:a,i) for i in 1:length(args)-3]...))),args[4:end]...))
            f===Core.Intrinsics.cglobal && return put!(fr,Core.eval(KBoot,Expr(:call,GlobalRef(Core.Intrinsics,:cglobal),args[1] isa Symbol ? QuoteNode(args[1]) : args[1] isa Tuple ? Expr(:tuple,map(z->z isa Symbol ? QuoteNode(z) : z,args[1])...) : args[1],args[2:end]...)))
            r=f(args...); HOOK[](f,args,r); return put!(fr,r)
        elseif f isa Core.Builtin; bump(prims,f); r= f in fast ? f(args...) : inw(w,f,args...); HOOK[](f,args,r); return put!(fr,r)
        elseif f isa Function && nameof(f) in (:_invoke_in_world,:invoke_in_world,:_call_in_world,:_call_in_world_total) && args[1] isa Integer
            bump(prims,:in_world); w=UInt(args[1]); f=args[2]; args=args[3:end]; continue
        elseif f===Base.rethrow; throw(isempty(args) ? fr.excs[end] : args[1])
        elseif f isa Core.OpaqueClosure; bump(leaves,:opaque); return put!(fr,f(args...))
        elseif !INFER[] && (f===Core.Compiler.return_type || f===Core.Compiler.typeinf_ext_toplevel); push!(inferred,(f,args,w)); bump(leaves,:inference); return put!(fr,inw(w,f,args...))
        elseif f===Base.current_exceptions; return put!(fr,Base.ExceptionStack(Any[(exception=e,backtrace=nothing) for g in st.frames for e in g.excs]))
        end
        push!(st.frames,frame(lookup(f,args,w),f,args,w)); maxdepth[]=max(maxdepth[],length(st.frames)); return nothing
    end
end
function step!(st::State)
    st.steps+=1; fr=st.frames[end]; PERM[] && (bump(persteps,fr.c.m); fr.pc==1 && bump(percalls,fr.c.m))
    try s=fr.c.ci.code[fr.pc]; exec!(st,fr,s) catch e; e isa InterruptException && rethrow(); raise!(st,e) end
    nothing
end
function exec!(st,fr,@nospecialize(s))
    s isa Expr && s.head===:(=) && (bump(forms,:assign); s=s.args[2])
    bump(forms, s isa Expr ? s.head : nameof(typeof(s)))
    if s isa Core.ReturnNode; ret!(st,ev(fr,s.val))
    elseif s isa Core.GotoNode; fr.pc=s.label; nothing
    elseif s isa Core.GotoIfNot; fr.pc = ev(fr,s.cond)::Bool ? fr.pc+1 : s.dest; nothing
    elseif s isa Core.EnterNode; push!(fr.handlers,(s.catch_dest,length(fr.excs),st.scope)); isdefined(s,:scope) && (st.scope=ev(fr,s.scope)); fr.pc+=1; nothing
    elseif s isa Core.NewvarNode; fr.slots[s.slot.id]=U; fr.pc+=1; nothing
    elseif s isa Expr
        h=s.head
        if h===:call; call!(st,fr,ev(fr,s.args[1]),Any[ev(fr,a) for a in @view s.args[2:end]],fr.world)
        elseif h===:foreigncall; fcall!(st,fr,s)
        elseif h===:foreignglobal
            nm=ccname(fr,s.args[1]); bump(cc,Symbol("global:",nm isa Tuple ? nm[1] : nm))
            q(z)=z isa Symbol ? QuoteNode(z) : z
            put!(fr,Base.invokelatest(get!(()->Core.eval(KBoot,Expr(:function,Expr(:tuple),Expr(:block,Expr(:foreignglobal,nm isa Tuple ? Expr(:tuple,map(q,nm)...) : q(nm),s.args[2:end]...)))),wrappers,(:global,nm))))
        elseif h===:new; T=ev(fr,s.args[1]); as=Any[ev(fr,a) for a in @view s.args[2:end]]; put!(fr,ccall(:jl_new_structv,Any,(Any,Ptr{Any},UInt32),T,as,length(as)))
        elseif h===:splatnew; put!(fr,ccall(:jl_new_structt,Any,(Any,Any),ev(fr,s.args[1]),ev(fr,s.args[2])))
        elseif h===:leave; for t in s.args; t===nothing && continue; (_,_,sc)=pop!(fr.handlers); st.scope=sc; end; fr.pc+=1; nothing
        elseif h===:pop_exception; pop!(fr.excs); fr.pc+=1; nothing
        elseif h===:latestworld; fr.c.m===nothing && (fr.world=Base.get_world_counter()); put!(fr,nothing)
        elseif h in (:meta,:loopinfo,:inbounds,:gc_preserve_begin,:gc_preserve_end,:aliasscope,:popaliasscope); put!(fr,nothing)
        elseif h===:cfunction || h===:new_opaque_closure; bump(leaves,h); put!(fr,Core.eval(fr.c.m.module,s))
        else put!(fr,ev(fr,s)) end
    else put!(fr,ev(fr,s)) end
end
run!(st,n=typemax(Int))=(while !st.done && n>0; step!(st); n-=1; end; st)
start(@nospecialize(f),args...)=(a=Any[args...]; w=Base.get_world_counter(); State([frame(lookup(f,a,w),f,a,w)],false,false,nothing,Core.current_scope(),0))
thunk(ci::Core.CodeInfo)=State([Frame(Code(ci,0,false,Core.svec(),nothing),1,Any[U for _ in ci.slotnames],Any[U for _ in ci.code],[],[],Base.get_world_counter(),nothing)],false,false,nothing,Core.current_scope(),0)
# one statement of a file, as `include` runs it. FRONT: lowering runs as data too
const LIMIT=Ref(50_000_000)
function top(mod::Module,@nospecialize(x),ln)
    x isa Expr || return x isa Symbol ? inw(Base.get_world_counter(),getglobal,mod,x) : x
    if x.head===:toplevel || x.head===:block&&false; v=nothing; for y in x.args; y isa LineNumberNode ? (ln=y) : (v=top(mod,y,ln)); end; return v; end
    if x.head===:module || (x.head===:macrocall && false)
        bump(leaves,:module); nm=x.args[end-1]; m=Core.eval(mod,Expr(:module,x.args[1:end-1]...,Expr(:block))); 
        for y in x.args[end].args; y isa LineNumberNode ? (ln=y) : top(m,y,ln); end; return m
    end
    y = if FRONT[]
        st=run!(start(Base.JuliaLowering.core_lowering_hook,mod,x,Base.get_world_counter(),false,ln),LIMIT[]); total[]+=st.steps
        st.failed && throw(st.val); r=st.val; r isa Core.SimpleVector ? r[1] : r
    else Meta.lower(mod,x) end
    y isa Expr && y.head===:thunk || (y isa Expr && y.head in (:toplevel,:module) && return top(mod,y,ln); y isa Expr && y.head===:error && error(y.args[1]); return y isa Union{Symbol,Expr,GlobalRef} ? Core.eval(mod,y) : y)
    st=run!(thunk(y.args[1]),LIMIT[]); total[]+=st.steps
    st.done || error("KBoot: step limit"); st.failed && throw(st.val); st.val
end
function file(path; mod=Main)
    src=read(path,String)
    ex = if FRONT[]; st=run!(start(Base.JuliaSyntax.core_parser_hook,src,path,1,0,:all),LIMIT[]); total[]+=st.steps; st.failed && return (false,st.val); st.val[1]
    else Meta.parseall(src;filename=path) end
    try Base.invokelatest(top,mod,ex,LineNumberNode(1,Symbol(path))); (true,nothing) catch e; (false,e) end
end
end
