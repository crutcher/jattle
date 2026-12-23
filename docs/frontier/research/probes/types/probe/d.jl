using Random; Random.seed!(11)
struct B{T} end
atoms=["Int","String","Float64","Real","Integer","Number","Any","Union{Int,String}"]
bnds=["Any","Real","Integer","Union{Int,String}"]
function gen(d)
  r=rand(1:(d>0 ? 8 : 5))
  r<=2 && return rand(atoms)
  r<=4 && return rand(["T","S"])
  r==5 && return "B"
  r==6 && return "B{$(gen(d-1))}"
  r==7 && return "Union{$(gen(d-1)),$(gen(d-1))}"
  return "Tuple{$(gen(d-1)),$(gen(d-1))}"
end
vals=Any[1,"a",1.5,true,(1,1),(1,"a"),B{Int}(),B{String}(),B{Real}(),B{B{Int}}(),B{Union{Int,String}}()]
ms=Base.morespecific
function main()
  calls=0; res=0; amb=0; bad=0; ex=nothing; errs=0; spfail=0
  t0=time()
  for trial in 1:2500
    time()-t0>70 && break
    m=Module(); Core.eval(m, :(const B=$B))
    ar=rand(1:2); ok=true
    for k in 1:rand(2:5)
      args=join(["x$i::$(gen(2))" for i in 1:ar],",")
      wh=String[]
      for v in ("T","S"); occursin(Regex("\\b$v\\b"),args) && push!(wh,"$v<:$(rand(bnds))"); end
      try Core.eval(m, Meta.parse("f($args) where {$(join(wh,","))} = $k")) catch e; errs+=1 end
    end
    isdefined(m,:f) || continue
    f=Core.eval(m,:f); meths=collect(Base.invokelatest(methods,f))
    isempty(meths) && continue
    for c in 1:30
      xs=Any[rand(vals) for i in 1:ar]; ct=Tuple{typeof(f),map(typeof,xs)...}
      app=[x for x in meths if ct<:x.sig]
      win=[a for a in app if all(b->a===b || ms(a.sig,b.sig), app)]
      want = length(win)>=1 ? win[1] : nothing
      got = try Base.invokelatest(which,f,Tuple{map(typeof,xs)...}) catch; nothing end
      calls+=1; got===nothing || (res+=1); (!isempty(app) && isempty(win)) && (amb+=1)
      if got!==want
        bad+=1; w=(string.(meths), map(typeof,xs), string(got), string(want)); (ex===nothing || length(string(w))<length(string(ex))) && (ex=w)
      end
    end
  end
  println("calls $calls resolved $res ambiguous $amb disagreements $bad defn_errors $errs")
  println(ex)
end
main()
