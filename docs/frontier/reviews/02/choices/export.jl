# Exports recorded method choices from rc1 for Verne's `types` and `dispatch` to answer.
# julia export.jl PROGRAM QUERIES OUT: runs PROGRAM natively, so that its types and methods exist, then for each line
# `CALL TUPLE => SIGNATURE` of QUERIES writes the call's type, every method of that function that is visible, and rc1's answer.
#
# One item a line; an item's number is its line's, from 0. Items refer to earlier items only.
#   D wrapper sup flags name(hex) params..      a declaration (sup: item or -1; params: tITEM iWORD b0 b1 sHEX)
#   N any | bot | nom D | uni t.. | tup t.. | va r t.. | tof t | egal KIND-D t           a node of the closed store
#   G cl N | app w args.. | bv k | all name(hex) lb ub body | uni g.. | tup g.. | va r g.. | tof g   a node of the open store
#   B k                                          builtin declaration k
#   M A item world | M G item world | M X reasons ; then a tab, features, a tab, the signature's text      a method
#   Q qid A item|G item|X reasons ; winner's M (-1 none); flags; a tab; M:applies:why ..; a tab; static parameters (hex, by |); a tab; text
module Ex
const B=Any[Number,Real,Integer,Signed,Unsigned,AbstractFloat,Bool,Int8,Int16,Int32,Int64,Int128,UInt8,UInt16,UInt32,UInt64,UInt128,Float16,Float32,Float64,Nothing,
  Core.AnyType,DataType,Union,UnionAll,Core.TypeofBottom,Core.TypeEq,Function,Core.Builtin,AbstractArray{Int64,1},AbstractRange{Int64},OrdinalRange{Int64,Int64},
  AbstractUnitRange{Int64},UnitRange{Int64},Core.TypeEgal,Symbol,AbstractString,String,AbstractChar,Char]
const W=Any[AbstractArray,AbstractRange,OrdinalRange,AbstractUnitRange,UnitRange]
const lines=String[]; const byline=Dict{String,Int}(); const decls=IdDict{Any,Any}(); const wraps=IdDict{Any,Int}()
hex(s)=(z=string(s); isempty(z) ? "-" : bytes2hex(codeunits(z)))
item(s)=get!(()->(push!(lines,s); length(lines)-1),byline,s)
for (i,w) in enumerate(W); wraps[Base.unwrap_unionall(w).name]=i-1; end
wrap(tn)=get!(()->length(wraps),wraps,tn)
struct A; id::Int; end; struct G; id::Int; end; struct X; why::Set{String}; end
x1(s)=X(Set([s]))
opened(r)= r isa A ? item("G cl $(r.id)") : r.id
bad(rs)=(s=Set{String}(); for r in rs; r isa X && union!(s,r.why); end; isempty(s) ? nothing : X(s))
nom(d::Int)=A(item("N nom $d"))
param(@nospecialize(p),env)= p isa Int64 ? "i$(reinterpret(UInt64,p))" : p isa Bool ? "b$(Int(p))" : p isa Symbol ? "s$(hex(p))" :
    (p isa Type || p isa TypeVar) ? conv(p,env) : x1("value parameter: "*(p isa Tuple ? "tuple of symbols" : string(typeof(p))))
parg(r)= r isa String ? r : "t$(r.id)"
garg(r)= r isa String ? r : "t$(opened(r))"
function decl(@nospecialize(t),ps)     # the declaration of closed DataType t, its parameters converted
    haskey(decls,t) && return decls[t]
    i=findfirst(b->b===t,B)
    i===nothing || return decls[t]=item("B $(i-1)")
    decls[t]=x1("supertype names the type itself")
    s=supertype(t)
    sup = s===Any ? -1 : begin r=conv(s,TypeVar[]); r isa X && return decls[t]=X(Set("supertype has: ".*collect(r.why)));
        r isa A || return decls[t]=x1("supertype has an inner where"); parse(Int,split(lines[r.id+1])[3]) end
    fl=(isabstracttype(t) ? 1 : 0)|(isprimitivetype(t) ? 2 : 0)|(ismutabletype(t) ? 4 : 0)|(isbitstype(t) ? 8 : 0)
    w=isempty(ps) ? 65535 : wrap(t.name)
    push!(lines,join(["D",w,sup,fl,hex(t),parg.(ps)...]," ")); decls[t]=length(lines)-1
end
function conv(@nospecialize(t),env)
    t===Any && return A(item("N any")); t===Union{} && return A(item("N bot"))
    if t isa TypeVar; i=findlast(v->v===t,env); return i===nothing ? x1("free type variable") : G(item("G bv $(length(env)-i)")); end
    if t isa UnionAll
        l=conv(t.var.lb,env); u=conv(t.var.ub,env); b=conv(t.body,[env;t.var]); e=bad((l,u,b)); e===nothing || return e
        return G(item("G all $(hex(t.var.name)) $(opened(l)) $(opened(u)) $(opened(b))"))
    end
    if t isa Union; rs=Any[conv(m,env) for m in Base.uniontypes(t)]; return many("uni",rs); end
    if t isa Core.TypeEq; r=conv(t.T,env); r isa X && return r; return r isa A ? A(item("N tof $(r.id)")) : G(item("G tof $(r.id)")); end
    if t isa Core.TypeEgal
        t.T isa UnionAll && return x1("type value that is a UnionAll"); r=conv(t.T,env); r isa X && return X(Set("type value with ".*collect(r.why)))
        r isa A || return x1("type value with an inner where"); k=decl(typeof(t.T),[]); return A(item("N egal $k $(r.id)"))
    end
    t isa DataType || return x1("other: "*string(typeof(t)))
    if t.name===Tuple.name
        ps=collect(Any,t.parameters); isempty(ps) && return A(item("N tup"))
        if ps[end] isa Core.TypeofVararg
            v=pop!(ps); r=conv(isdefined(v,:T) ? v.T : Any,env); rs=Any[conv(p,env) for p in ps]
            isdefined(v,:N) && push!(rs,x1("Vararg with a length variable"))
            e=bad([r;rs]); e===nothing || return e
            return many("va",[r;rs])
        end
        return many("tup",Any[conv(p,env) for p in ps])
    end
    ps=Any[param(p,env) for p in t.parameters]; e=bad(ps); e===nothing || return e
    if any(p->p isa G,ps); return G(item(join(["G app",wrap(t.name),garg.(ps)...]," "))); end
    d=decl(t,ps); d isa X ? d : nom(d)
end
function many(op,rs); e=bad(rs); e===nothing || return e
    all(r->r isa A,rs) ? A(item(join(["N",op,(r.id for r in rs)...]," "))) : G(item(join(["G",op,opened.(rs)...]," "))) end
# what an open signature has that the match in `sub_env` has no rule for
function feats(@nospecialize(sig))
    f=Set{String}(); env=TypeVar[]; while sig isa UnionAll; push!(env,sig.var); hw(sig.var.ub)&&push!(f,"where in a bound"); fr(sig.var.ub,env)||fr(sig.var.lb,env) ? push!(f,"bound names a variable") : nothing; sig.var.lb===Union{}||push!(f,"lower bound"); sig=sig.body; end
    walk(sig,env,false,f,true); f
end
fr(@nospecialize(t),env)=any(v->Base.has_typevar(t,v),env)
hw(@nospecialize(t))= t isa UnionAll || (t isa Union ? hw(t.a)||hw(t.b) : t isa Core.TypeEq ? hw(t.T) : t isa DataType ? any(p->p isa Type&&hw(p)||(p isa Core.TypeofVararg&&isdefined(p,:T)&&hw(p.T)),t.parameters) : false)
function walk(@nospecialize(t),env,inv,f,top=false)
    if t isa UnionAll; push!(f,t===Type ? "Type (any type value)" : inv ? "inner where, under a type's parameter" : "inner where"); walk(t.body,[env;t.var],inv,f); inv||nothing; return; end
    if t isa Union; (fr(t,env) && inv) && push!(f,"union with a variable, under a type's parameter"); walk(t.a,env,inv,f); walk(t.b,env,inv,f); return; end
    if t isa Core.TypeEq; (fr(t,env)||hw(t)) && (push!(f,"Type{T} with a variable"); walk(t.T,env,true,f)); return; end
    if t isa Core.TypeofVararg; isdefined(t,:T) && walk(t.T,env,inv,f); return; end
    if t isa DataType && (fr(t,env)||hw(t)); for p in t.parameters; (p isa Type||p isa Core.TypeofVararg) && walk(p,env,inv||t.name!==Tuple.name,f); end; end
end
# Why a call isn't under a signature, by the cheapest test that shows it. l: the number of arguments; c: a closed element that the argument
# isn't under; w: a type name that isn't among the argument's supertypes, or Type{..} against something that is no type; b: a variable's closed bound;
# d: only the full search tells.
function whynot(@nospecialize(tt),@nospecialize(sig))
    env=TypeVar[]; while sig isa UnionAll; push!(env,sig.var); sig=sig.body; end
    as=tt.parameters; bs=collect(Any,sig.parameters); va=nothing
    if !isempty(bs) && bs[end] isa Core.TypeofVararg; v=pop!(bs); va=isdefined(v,:T) ? v.T : Any; end
    (length(as)<length(bs) || (va===nothing && length(as)>length(bs))) && return 'l'
    best='d'; for i in 1:length(as); r=refute(as[i],i<=length(bs) ? bs[i] : va,env); r!='d' && (best = best=='c'||r=='c' ? 'c' : best=='w'||r=='w' ? 'w' : r); end
    best
end
function refute(@nospecialize(a),@nospecialize(b),env)
    if b isa Union; x=refute(a,b.a,env); y=refute(a,b.b,env); return x=='d'||y=='d' ? 'd' : x==y ? x : x in "bw"&&y in "bw" ? 'w' : 'w'; end
    if b isa TypeVar; u=b.ub; return fr(u,env)||hw(u) ? 'd' : a<:u ? 'd' : 'b'; end
    fr(b,env)||hw(b) || return a<:b ? 'd' : 'c'
    while b isa UnionAll; env=[env;b.var]; b=b.body; end
    b isa Union && return refute(a,b,env)
    b isa Core.TypeEq && return a isa Core.TypeEq||a isa Core.TypeEgal||a===Core.TypeofBottom||(a isa Type&&a<:Core.AnyType) ? 'd' : 'w'
    b isa DataType || return 'd'
    a isa DataType || return b.name===Tuple.name || !(typeof_kind(a)<:Base.typename(b).wrapper) ? 'w' : 'd'
    b.name===Tuple.name && a.name!==Tuple.name && return 'w'
    x=a; while x!==Any; x.name===b.name && return 'd'; x=supertype(x); end
    'w'
end
typeof_kind(@nospecialize a)= a isa Core.TypeEgal ? typeof(a.T) : Any
# What a yes needs: V a variable, of the signature or of a `where` inside it, that stands for a value; U a variable that nothing determines; the rest from the signature's features
function whyyes(@nospecialize(tt),@nospecialize(sig))
    sig=hoist(sig); sig isa UnionAll || return ""
    (_,sp)=ccall(:jl_type_intersection_with_env,Any,(Any,Any),tt,sig)::Core.SimpleVector
    any(z->!(z isa Type||z isa TypeVar||z isa Core.SimpleVector),sp) ? "V" : any(z->z isa Core.SimpleVector,sp) ? "U" : ""
end
# With HOIST=1, a `where` inside a signature, in a tuple's element or a union's member there, is moved to the front with a variable of its own:
# Tuple{f, Vector} is written Tuple{f, Array{T,1}} where T, which is the same type.
function hoist(@nospecialize(sig))
    vs=TypeVar[]; while sig isa UnionAll; push!(vs,sig.var); sig=sig.body; end
    h(@nospecialize(t))= t isa UnionAll ? (v=TypeVar(t.var.name,t.var.lb,t.var.ub); push!(vs,v); h(t{v})) : t isa Union && hw(t) ? Union{h(t.a),h(t.b)} :
        t isa DataType && t.name===Tuple.name && hw(t) ? Tuple{(h(p) for p in t.parameters)...} : t
    b=h(sig); for v in reverse(vs); b=UnionAll(v,b); end; b
end
const mids=IdDict{Method,Int}(); const mlines=String[]
mid(m)=get!(mids,m) do
    r=conv(haskey(ENV,"HOIST") ? hoist(m.sig) : m.sig,TypeVar[]); s= r isa A ? "A $(r.id)" : r isa G ? "G $(r.id)" : "X "*replace(join(sort!(collect(r.why)),";"),' '=>'_')
    push!(mlines,"M $s $(r isa X ? "" : m.primary_world)\t"*join(sort!(collect(feats(m.sig))),";")*"\t"*replace(string(m.sig),'\n'=>' ')*"\t"*string(m.module,".",m.name," ",basename(string(m.file)),":",m.line)); length(mlines)-1
end
strip_(s)=replace(s,r"@world\((\w+), \d+:\d+\)"=>s"\1")
function older(n); w=Base.get_world_counter(); new=getglobal(Main,n); while w>0; w-=1; o=try Base.invoke_in_world(w,getglobal,Main,n) catch; nothing end; o===nothing || o===new || return o; end; end
function reading(a)
    tt=nothing
    for z in (a,replace(a,r"typeof\(([^\w\s()\"]+)\)"=>s"typeof(getfield(Base,Symbol(\"\1\")))"),replace(a,r"@world\((\w+), (\d+):\d+\)"=>s"Main.Ex.older(:\1)"))
        y=try Core.eval(Main,Meta.parse(z)) catch; nothing end; y isa DataType || continue; tt=y; strip_(string(y))==strip_(a) && break; end
    tt
end
readcall(l)=(a=first(split(l," => ",limit=2)); tt=reading(a); tt===nothing || strip_(string(tt))!=strip_(a) ? nothing : tt)
function chosen(@nospecialize(tt)); x=Ref{UInt}(0); y=Ref{UInt}(typemax(UInt)); ccall(:jl_gf_invoke_lookup_worlds,Any,(Any,Any,Csize_t,Ptr{Csize_t},Ptr{Csize_t}),tt,nothing,Base.get_world_counter(),x,y); end
function run(qs,out)
    w=Base.get_world_counter(); qlines=String[]; n=0
    for (qi,l) in qs
        a,b=split(l," => ",limit=2)
        tt=reading(a)
        if tt===nothing ? occursin(r"\bType\{",a) : any(p->p isa Core.TypeEq,tt.parameters); push!(qlines,"L $qi type value with a free type variable\t"*l); continue; end
        if tt===nothing || strip_(string(tt))!=strip_(a); push!(qlines,"L $qi "*(tt===nothing ? "unreadable" : "reads back otherwise")*"\t"*l); continue; end
        f=tt.parameters[1]; ms=Base._methods_by_ftype(Tuple{f,Vararg{Any}},-1,w)
        x=Ref{UInt}(0); y=Ref{UInt}(typemax(UInt)); r=ccall(:jl_gf_invoke_lookup_worlds,Any,(Any,Any,Csize_t,Ptr{Csize_t},Ptr{Csize_t}),tt,nothing,w,x,y)
        got= r===nothing ? "none" : string(r.method.sig)
        if strip_(got)!=strip_(b); push!(qlines,"L $qi another world\t"*l*"\t"*got); continue; end
        all_=Method[z.method for z in ms]; ap=Bool[tt<:z.sig for z in all_]
        if r!==nothing && !(r.method in all_); push!(qlines,"L $qi winner not listed\t"*l); continue; end
        c=conv(tt,TypeVar[]); cs= c isa A ? "A $(c.id)" : c isa G ? "G $(c.id)" : "X "*replace(join(sort!(collect(c.why)),";"),' '=>'_')
        A_=all_[ap]; strict= r===nothing ? 2 : Int(all(z->z===r.method || (r.method.sig<:z.sig && !(z.sig<:r.method.sig)),A_))
        sp= r===nothing ? "" : join((hex(string(z)) for z in r.sparams),"|")
        push!(qlines,"Q $qi $cs $(r===nothing ? -1 : mid(r.method)) $(length(A_)) $strict\t"*join((string(mid(z),":",Int(q),":",q ? (whynot(tt,z.sig)=='d' || error("unsound: ",tt," ",z.sig); whyyes(tt,z.sig)) : whynot(tt,z.sig)) for (z,q) in zip(all_,ap))," ")*"\t$sp\t"*l)
    end
    open(out,"w") do io; foreach(l->println(io,l),lines); foreach(l->println(io,l),mlines); foreach(l->println(io,l),qlines); end
end
end
if ARGS[1]!="-"
    let o=stdout, e=stderr
        redirect_stdout(devnull); redirect_stderr(devnull)
        try Base.include(Main,abspath(ARGS[1])) catch; end
        redirect_stdout(o); redirect_stderr(e)
    end
end
if length(ARGS)>3; include(joinpath(@__DIR__,"ir.jl")); Base.invokelatest(Ir.run,[split(l,'\t',limit=2)[2] for l in eachline(ARGS[2])],ARGS[3])
else Base.invokelatest(Ex.run,[(split(l,'\t',limit=2)...,) for l in eachline(ARGS[2])],ARGS[3]); end
