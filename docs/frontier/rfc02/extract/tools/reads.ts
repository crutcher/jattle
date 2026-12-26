// Open small read-only Do programs at the continuation. Nothing here
// can absorb a write. The resulting contract always compares both
// result and state.
import {rows,eq,signature,type Term} from "./source"
import {borrow,emit,extensions,lower,model,own,ty,use,val,type Env,type Value} from "./lower"

const programs=new Set(["typeof_row","thread_row","started","generating","finalizing"])
function open(t:Term,env:Env,k:(v:Value)=>Value):Value{
  const [a,b,c]=t.args
  if(t.op==="give")return k(lower(a,env))
  if(t.op==="definitions")return k(val("&heap.defs","Defs",true))
  if(t.op==="cell"){
    const p=borrow(lower(a,env)),i=borrow(lower(b,env))
    return k(val("cell("+p+", "+i+", heap)","Option<Cell>"))
  }
  if(t.op==="bind"){
    return open(b,env,y=>{
      const next=new Map(env)
      next.set(a.op,y)
      return open(c,next,k)
    })
  }
  if(programs.has(t.op)){
    const r=rows(t.op==="typeof_row"?"TypeRows":"Tasks",t.op)[0],next=new Map(env)
    eq(r.lhs).args.forEach((p,i)=>next.set(p.op,lower(t.args[i],env)))
    return open(eq(r.rhs),next,k)
  }
  throw Error("cannot inline Do "+t.op)
}
export function installReads(){
  extensions.push((t,env,want)=>{
    const p=t.args.map(x=>()=>borrow(lower(x,env)))
    if(t.op==="hidden"||t.op==="same_ref"){
      return val(t.op+"("+p[0]()+", "+p[1]()+")",t.op==="same_ref"?"bool":"Nat")
    }
    if(!env.has("$heap"))return
    if(t.op==="value")return open(t.args[0],env,r=>val("Got::Got(Next::gives("+own(r)+"))","Got<Next>"))
    if(t.op==="bind"){
      return open(t.args[1],env,y=>{
        const next=new Map(env)
        next.set(t.args[0].op,y)
        return lower(t.args[2],next,want)
      })
    }
  })
}
export function reader(fn:string) {
  const types=signature("Tasks",fn).map(ty)
  const ret=types.pop()!,env:Env=new Map()
  const args=types.map((t,i)=>{
    env.set("p"+i,val("p"+i,t,true))
    return {op:"p"+i,args:[]}
  })
  const body=open({op:fn,args},env,r=>val("Got::Got("+own(r)+")",ret))
  const call=use("Tasks")+"."+fn+types.map((t,j)=>" "+model("p"+j,t)).join("")
  return emit("tasks_"+fn,types.map((t,j)=>"p"+j+": &"+t).join(", ")+", heap: &State",ret,
    "(me : _) → (result, heap.now) ≡ "+use("Verbs")+".perform me ("+call+") heap.now",body.code)
}
