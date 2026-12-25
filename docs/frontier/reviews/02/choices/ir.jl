# Which statements of the methods that a run chose can Verne's `ir` hold? julia ir.jl PROGRAM QUERIES OUT
# A line for each method chosen: `K label TAB signature TAB generated? TAB statements TAB missing`, where missing lists, for each statement that `ir`
# can't hold, `INDEX:PIECE+PIECE`; then for a method that it can hold whole, its code for the driver: `C nslots nargs isva` and one `S ..` a statement.
module Ir
const names3=(Main,Base,Core)
hex(s)=(z=string(s); isempty(z) ? "-" : bytes2hex(codeunits(z)))
# a literal as `base::Value`, or what is missing
function value(@nospecialize(v))
    v isa Int64 && return "i$(reinterpret(UInt64,v))"; v isa Bool && return "b$(Int(v))"; v===nothing && return "n"; v isa Float64 && return "f$(reinterpret(UInt64,v))"
    v isa String && return "q$(hex(v))"; v isa Symbol && return "s$(hex(v))"; v isa Char && return "c$(reinterpret(UInt32,v))"
    v isa Tuple && (all(x->value(x) isa String,v) ? (return "u") : return value(v[findfirst(x->!(value(x) isa String),v)]))
    v isa Type && return v isa UnionAll || Base.has_free_typevars(v) ? :LU : "t"
    v isa Function && fieldcount(typeof(v))==0 && return "g"
    v isa Union{Integer,Float32,Float16} && return :LN
    v isa Module && return :LM; v isa Union{Expr,LineNumberNode,GlobalRef,QuoteNode} && return :LE
    isstructtype(typeof(v)) && !ismutable(v) && all(i->isdefined(v,i) && value(getfield(v,i)) isa String,1:nfields(v)) && return "o"
    :LO
end
const W=Dict(:LU=>"literal: a type with a `where`",:LN=>"literal: a number other than Int64, Float64, Bool",:LM=>"literal: a module",:LE=>"literal: quoted code",:LO=>"literal: another object")
function operand(@nospecialize(x),miss)
    x isa Core.SlotNumber && return "_$(x.id)"; x isa Core.SSAValue && return "%$(x.id)"; x isa Core.Argument && return "_$(x.n)"
    if x isa GlobalRef; i=findfirst(==(x.mod),names3); i===nothing && (push!(miss,"operand: a global of another module"); return ""); return "$("MBC"[i])$(hex(x.name))"; end
    if x isa Expr
        push!(miss, x.head===:static_parameter ? "operand: static parameter" : x.head===:boundscheck ? "statement: boundscheck" : "operand: $(x.head)"); return ""
    end
    v=value(x isa QuoteNode ? x.value : x); v isa Symbol ? (push!(miss,W[v]); "") : "L"*v
end
ops(xs,miss)=join([operand(x,miss) for x in xs]," ")
sp(@nospecialize(a))= a isa Expr ? a.head===:static_parameter || any(sp,a.args) : false
function rhs(@nospecialize(s),miss,assigned)
    if s isa Expr
        s.head===:call && return "call "*ops(s.args,miss)
        s.head===:new && (assigned && push!(miss,"assignment: from `new`"); return "new "*ops(s.args,miss))
        s.head===:static_parameter && (push!(miss,"operand: static parameter"); return "")
        s.head===:isdefined && s.args[1] isa Core.SlotNumber && !assigned && return "isdefined $(s.args[1].id)"
        foreach(a->a isa Expr && a.head!==:static_parameter || operand(a,s.head in (:foreigncall,:foreignglobal,:meta,:loopinfo,:cfunction,:copyast,:method) ? String[] : miss),s.args)
s.head===:foreigncall && any(sp,s.args) && push!(miss,"operand: static parameter")
        push!(miss,"statement: $(s.head)"); return ""
    end
    "atom "*operand(s,miss)
end
function stmt(@nospecialize(s),miss)
    s isa Core.GotoNode && return "goto $(s.label)"; s isa Core.GotoIfNot && return "ifnot $(operand(s.cond,miss)) $(s.dest)"
    s isa Core.ReturnNode && return isdefined(s,:val) ? "ret "*operand(s.val,miss) : "unreachable"
    s isa Core.NewvarNode && return "newvar $(s.slot.id)"; s isa Core.EnterNode && (push!(miss,"statement: enter (try)"); return "")
    if s isa Expr
        s.head===:latestworld && return "latestworld"
        s.head in (:leave,:pop_exception,:the_exception) && (push!(miss,"statement: enter (try)"); return "")
        if s.head===:(=); t=s.args[1]
            t isa Core.SlotNumber || push!(miss,"assignment: to a global"); return "assign $(t isa Core.SlotNumber ? t.id : 0) "*rhs(s.args[2],miss,true); end
    end
    rhs(s,miss,false)
end
label(m)="$(m.module).$(m.name) $(basename(string(m.file))):$(m.line)"
function write_(io,m,gen,@nospecialize(ci))
    ci isa Core.CodeInfo || return println(io,"K $(label(m))\t$(m.sig)\tnocode\t0\t")
    ls=String[]; ms=String[]
    for (i,s) in enumerate(ci.code); miss=String[]; push!(ls,stmt(s,miss)); isempty(miss) || push!(ms,"$i:"*join(sort!(unique(miss)),"+")); end
    println(io,"K $(label(m))\t",replace(string(m.sig),'\n'=>' '),"\t$(gen ? "generated" : "")\t$(length(ci.code))\t",join(ms,"|"))
    if isempty(ms); println(io,"C $(length(ci.slotnames)) $(m.nargs) $(Int(m.isva))"); foreach(x->println(io,"S ",x),ls); end
end
# the methods that the run logged (`meth MODULE.NAME FILE:LINE`) and that no choice here names
function logged(line)
    n,at=split(line[6:end],' ',limit=2); mod=Main; parts=split(n,'.'); i=1
    while i<length(parts) && isdefined(mod,Symbol(parts[i])) && getglobal(mod,Symbol(parts[i])) isa Module; mod=getglobal(mod,Symbol(parts[i])); i+=1; end
    nm=Symbol(join(parts[i:end],'.')); isdefined(mod,nm) || return nothing
    f=getglobal(mod,nm); for m in methods(f); label(m)==line[6:end] && return m; end; nothing
end
function run(qs,out)
    w=Base.get_world_counter(); seen=Set{Any}()
    open(out,"w") do io
        for l in qs
            tt=Core.eval(Main,:(Ex.readcall($l))); tt===nothing && continue
            r=Core.eval(Main,:(Ex.chosen($tt))); r===nothing && continue
            m=r.method; m in seen && continue; push!(seen,m); gen=isdefined(m,:generator)
            write_(io,m,gen,gen ? Core.Compiler.get_staged(Base.specialize_method(m,r.spec_types,r.sparams),w) : Base.uncompressed_ir(m))
        end
        a,b=split(splitext(basename(out))[1],'-',limit=2); labels=Set(label(m) for m in seen)
        for l in eachline(joinpath(ENV["STATS"],a,b*".st.stats"))
            startswith(l,"meth ") && !(l[6:end] in labels) || continue; m=logged(l)
            m===nothing || isdefined(m,:generator) || (push!(seen,m); write_(io,m,false,Base.uncompressed_ir(m)))
        end
    end
end
end
