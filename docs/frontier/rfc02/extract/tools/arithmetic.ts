import {workers} from "./effects"
// The numeric tables return functions. Specialise each successful lookup
// at fresh variables of the indicated types (the interface in transcribe).
import {eq,term,rows,signature,type Term,type Primitive} from "./source"
import {lower,own,ty,functions,inputs,argsOf,val,use,emit,type Env} from "./lower"

export function arithmetic(r:Primitive) {
  const {mod,fn,name}=r
  const k=use("Names")+"."+name, b=use(mod), l=use("Lists")
  if(fn==="checked_quotient") {
    const j=eq(r.rhs).args[0].op
    const fits=rows(mod,"fits_checked").find(x=>x.lhs.split(" ")[1]===j)
    const test=fits??rows(mod,"fits_quotient").find(x=>x.lhs.split(" ")[1]===j||x.lhs.split(" ")[1]==="_")!
    const env:Env=new Map(["w","a","b"].map((n,i)=>[n,val("p"+i,"Nat",true)]))
    const cond=own(lower(eq(test.rhs),env))
    const goal="Some result ≡ "+l+".if_some ("+b+".checked_quotient "+k+") (λ j. cond ("+b+".fits_checked j p0.now p1.now p2.now) ("+l+".if_some ("+b+".quotient j) (λ f. f p0.now p1.now p2.now)) None)"
    workers.push({row:r,inputs:Array.from({length:3},()=>({type:"Nat",byValue:false})),result:"Option<Nat>",goal})
    return emit(name,inputs(["Nat","Nat","Nat"]),"Option<Nat>",goal,"if "+cond+" { Some("+j+"(p0, p1, p2)) } else { None }")
  }
  let result=signature(mod,fn).at(-1)!
  const rhs=eq(r.rhs)
  if(result.op!=="Option"||rhs.op!=="some")throw Error("not a function selector")
  result=result.args[0]
  const ts:string[]=[]
  while(result.op==="→"){ts.push(ty(result.args[0]));result=result.args[1]}
  let body=rhs.args[0]
  const env:Env=new Map()
  const ns=body.op==="λ"?body.args[0].args:ts.map((_,i)=>term("x"+i))
  if(body.op==="λ")body=body.args[1]
  else body.args.push(...ns)
  if(ns.length!==ts.length)throw Error("partial application")
  ns.forEach((n,i)=>env.set(n.op,val("p"+i,ts[i],ts[i]==="Nat")))
  const code=own(lower(body,env))
  const goal="Some result ≡ "+l+".if_some ("+b+"."+fn+" "+k+") (λ f. f "+argsOf(ts)+")"
  functions.set(name,{name,types:[...ts,ty(result)]})
  workers.push({row:r,inputs:ts.map(type=>({type,byValue:false})),result:ty(result),goal})
  return emit(name,inputs(ts),ty(result),goal,code)
}

// Partial evaluation of the selector chain in on_one and on_two.
// The selected function is applied by the same compiler as above.
// Keep the type, width, signed overflow test and exceptions dynamic.
export function withType(r:Primitive) {
  const unary=r.fn==="one",fn=unary?"on_one":"on_two"
  const clauses=rows("Intrinsics",fn)
  if(clauses.some(c=>c.lhs.includes("N."+r.name+" ")))throw Error("separate "+fn+" clause")
  function specialise(x:Term,names:Map<string,string>):Term {
    const [a,b,c]=x.args
    if(x.op==="elim"){
      const key=names.get(a.args[0]?.op)
      if(!key)throw Error("dynamic selector "+a.op)
      const hit=rows("Bits",a.op).find(row=>row.lhs===a.op+" "+key)
      if(!hit)return specialise(c.args[1],names)
      const next=new Map(names),n=b.args[0].args[0].op
      next.set(n,a.op==="checked_quotient"?eq(hit.rhs).args[0].op:key)
      return specialise(b.args[1],next)
    }
    if(x.op==="fits_checked"||x.op==="fits_quotient"){
      const key=names.get(a.op)!
      const clause=rows("Bits",x.op).find(s=>s.lhs.split(" ")[1]===key)
      const ordinary=rows("Bits","fits_quotient").find(s=>[key,"_"].includes(s.lhs.split(" ")[1]))
      return eq((clause??ordinary)!.rhs)
    }
    if(x.op==="DIVIDE")return eq(rows("Intrinsics","DIVIDE")[0].rhs)
    return term(names.get(x.op)??x.op,...x.args.map(t=>specialise(t,names)))
  }
  const body=specialise(eq(clauses.at(-1)!.rhs),new Map([["i",r.name]]))
  const ts=unary?["Ty","Nat"]:["Ty","Nat","Nat"]
  const env:Env=new Map([["D",val("&heap.defs","Defs",true)]])
  ts.forEach((t,i)=>env.set(["t","a","b"][i],val("p"+i,t,true)))
  const name="on_"+r.name, result="Got<Val>"
  const app=use("Intrinsics")+"."+fn+" heap.now.defs "+use("Names")+"."+r.name+" "+argsOf(ts)
  const wrapped=unary?use("Intrinsics")+".intrinsic "+use("Names")+"."+r.name+" judge ("+use("State")+".bits p0.now p1.now ∷ [])":app
  const bind=unary?"(judge : "+use("Rows")+".Judge) → ":""
  const goal=bind+"(me : _) → (result, heap.now) ≡ "+use("Verbs")+".perform me ("+wrapped+") heap.now"
  const code=own(lower(body,env,result))
  workers.push({origin:r.name,row:{...r,mod:"Intrinsics",fn:unary?"intrinsic":fn,name},inputs:ts.map(type=>({type,byValue:false})),result,goal,reads:true})
  return emit("row_"+name,inputs(ts)+", heap: &State",result,goal,code)
}

// A float selector can be applied directly at each recognised type.
// Read the mapping from the size_of tests. Using the actual type in
// the contract also checks that each selected size is the right one.
export function floatSizes(){
  const sizes=new Map<string,string>()
  let test=eq(rows("Floats","size_of")[0].rhs)
  while(test.op==="cond"){
    const [check,result,rest]=test.args
    if(check.op!=="alike"||result.op!=="some")throw Error("unknown size test")
    sizes.set(check.args[0].op.slice(2),result.args[0].op)
    test=rest
  }
  if(test.op!=="none")throw Error("new float size case")
  return sizes
}

export function floatValue(r:Primitive,t:string,size:string){
  const unary=r.fn==="one_float"
  if(!unary&&r.fn!=="two_floats")throw Error("float selector "+r.fn)
  const name=r.name+"_"+size,ts=unary?["Nat"]:["Nat","Nat"]
  const type=use("Known")+"."+t,key=use("Names")+"."+r.name
  const fn=unary?"intrinsic":"on_two_floats"
  const call=use("Intrinsics")+"."+fn+" "+key+(unary?
    " judge ("+use("State")+".bits "+type+" p0.now ∷ [])":" "+type+" "+argsOf(ts))
  const bind=unary?"(judge : "+use("Rows")+".Judge) → ":""
  const goal=bind+"(me : _) (s : _) → (result, s) ≡ "+use("Verbs")+".perform me ("+call+") s"
  const args=ts.map((_,i)=>term("p"+i))
  const env:Env=new Map(args.map(v=>[v.op,val(v.op,"Nat",true)]))
  const body=term("give",term("bits",term("K."+t),term(r.name,term(size),...args)))
  const result="Got<Val>",code=own(lower(body,env,result))
  workers.push({origin:r.name,row:{...r,mod:"Intrinsics",name,fn},inputs:ts.map(type=>({type,byValue:false})),result,goal})
  return emit("row_"+name,inputs(ts),result,goal,code)
}
