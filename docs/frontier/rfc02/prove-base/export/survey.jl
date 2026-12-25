# How far does the way reach? Every function of Base (its public ones) that has a method for one, two or three `Int64`s in the
# files about whole numbers, run by the Julia-side kernel on edge values: does it agree, and are its primitives in Kernel.antt?
include("KBoot.jl")
const FILES=("int.jl","intfuncs.jl","div.jl","checked.jl","number.jl","operators.jl","promotion.jl","combinatorics.jl","fastmath.jl","bitcount.jl","hashing.jl","math.jl","float.jl","range.jl")
const HAVE=Set(m[1] for m in eachmatch(r"^  (\w+) : Primitive$"m,read(joinpath(@__DIR__,"../antt/src/Kernel.antt"),String)))
const NAMES=IdDict{Any,String}(Core.:(===)=>"egal",Core.:(<:)=>"subtype",Core._apply_iterate=>"apply_iterate",Core.throw=>"throw_",Core.tuple=>"tuple_",Core.ifelse=>"ifelse_",Core.memoryrefset! =>"memoryrefset")
used=Set{String}(); KBoot.HOOK[]=(f,a,r)->(push!(used,get(NAMES,f,string(nameof(f)))); nothing)
const E=Int[0,1,-1,2,7,-12,64,typemin(Int),typemax(Int)]
fs=Any[]
for M in (Base,Base.Checked), n in names(M)
    isdefined(M,n) || continue; f=getglobal(M,n); f isa Function && sizeof(f)==0 && !startswith(string(n),"#") && !(any(x->x===f,fs)) && !(f isa Core.Builtin) && push!(fs,f)
end
good=String[]; lack=Dict{String,Vector{String}}(); wrong=String[]; t0=time()
for f in fs, k in 1:3
    T=Tuple{ntuple(_->Int,k)...}; m=try which(f,T) catch; continue end
    basename(string(m.file)) in FILES && Base.isvarargtype(m.sig isa DataType ? m.sig.parameters[end] : Any)==false || continue
    time()-t0>40 && (push!(wrong,"(time) $(nameof(f))/$k"); continue)
    as= k==1 ? [(a,) for a in E] : k==2 ? [(a,b) for a in E[1:2:end] for b in E[1:2:end]] : [(a,b,c) for a in E[1:4:end] for b in E[2:3:end] for c in E[1:3:end]]
    empty!(used); why=""; done=0
    for a in as
        r=try (false,f(a...)) catch e; (true,e) end
        st=try KBoot.run!(KBoot.start(f,a...),20000) catch e; why=first(sprint(showerror,e),60); break end
        (st.done && st.failed==r[1] && (r[1] ? typeof(st.val)===typeof(r[2]) : isequal(st.val,r[2]))) ? (done+=1) : (why= st.done ? "another answer" : "too long"; break)
    end
    miss=setdiff(used,HAVE); s="$(nameof(f))/$k"
    why!="" ? push!(wrong,"$s: $why") : isempty(miss) ? push!(good,s) : foreach(x->push!(get!(Vector{String},lack,x),s),miss)
end
println(length(good)," agree on every edge value, with primitives that Kernel.antt has:\n  ",join(good," ")); 
println(length(union(String[],values(lack)...))," more need another primitive: "); for (p,l) in sort!(collect(lack);by=x->-length(x[2])); println("  ",p," ",length(l),"  ",first(join(l," "),110)); end
println(length(wrong)," the Julia-side kernel doesn't run:"); foreach(x->println("  ",x),wrong)
