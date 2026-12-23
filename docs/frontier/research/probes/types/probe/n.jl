# how much of Base's method signatures use invariant existentials outside use-site variance / lower bounds
function walk(t, acc)
  if t isa UnionAll
    v=t.var; v.lb!==Union{} && (acc[:lb]=true); walk(v.ub,acc); walk(t.body,acc)
  elseif t isa Union; walk(t.a,acc); walk(t.b,acc)
  elseif t isa DataType
    for p in t.parameters
      if t.name!==Tuple.name && t.name!==Type.body.name && p isa UnionAll
        q=p; while q isa UnionAll; q=q.body; end
        # nested existential under invariant: use-site iff each var is a direct parameter used once
        x=p; ok=true
        while x isa UnionAll
          v=x.var; b=Base.unwrap_unionall(p)
          (b isa DataType && count(y->y===v, b.parameters)==1) || (ok=false); x=x.body
        end
        ok || (acc[:nonuse]=true)
      end
      p isa Type && walk(p,acc)
    end
  elseif t isa Core.TypeofVararg
    isdefined(t,:T) && walk(t.T,acc); isdefined(t,:N) && (acc[:varargN]=true)
  end
end
n=0; c=Dict{Symbol,Int}()
seen=Set{Method}()
Base.visit(Core.methodtable) do m
  m in seen && return; push!(seen,m); global n+=1
  a=Dict{Symbol,Bool}(); try walk(m.sig,a) catch e; a[:err]=true end
  m.sig isa UnionAll && (a[:where]=true)
  for k in keys(a); c[k]=get(c,k,0)+1; end
end
println("methods ",n," ",c)
