// The constant cases of the induction. The shape of a fold determines
// how to project the hypotheses, and where to apply the induction hypothesis.
import {T,head,fn,j,nat,str,char,list,data,records,ctors,generic} from "./core"
import {ty,ref} from "./types"
import {tab,tag,ids,abstraction,fields,stem,isSmall,smallFolds} from "./alphabet"
import {pat,pr,groupOf,common,usesSupport} from "./support"
import {bind,lbind,tyBind,tyNames,goal,free,app} from "./logical"
import {historyDefinitions} from "./history"
import {clean} from "./modules"

export function small(){
  for(const [d,k] of smallFolds){
    const ds=data.get(d)!, a=generic.has(d)
    const shape=fn([...ds.map(c=>fn(fields(c).ts,"R")),a?[d,"A"]:d],"R")
    tag(k,shape,"S.denote S."+k,a?["A","R"]:["R"])
  }
  for(const [c,k] of isSmall){
    if(!ctors.has(c)||k=="lit")continue
    const info=ctors.get(c)!
    tag(k,ty(info.ty),"S.denote S."+k,generic.has(info.owner)?["A"]:[])
  }
  const pair=["×","A","B"]
  tag("pair",fn(["A","B"],pair),"S.denote S.pair",["A","B"])
  tag("fst",fn([pair],"A"),"S.denote S.fst",["A","B"])
  tag("snd",fn([pair],"B"),"S.denote S.snd",["A","B"])
}
export const Targs=(key:string,t:T)=>{
  const {shape,params}=tab.get(key)!
  const names=new Map<string,T>()
  function visit(a:T,b:T){
    if(typeof a=="string"){
      if(params.includes(a))names.set(a,b)
    }else a.forEach((x,i)=>visit(x,b[i]))
  }
  if(params.length)visit(shape,t)
  return params.map(p=>names.get(p)!)
}
export const patterns=(d:string,c:string,xs:string[])=>{
  if(d==str)return xs.length?"("+xs.join(" ∷ˢ ")+")":"[]ˢ"
  if(d==list)return xs.length?"("+xs.join(" ∷ ")+")":"[]"
  if(d==nat)return xs.length?"(suc "+xs[0]+")":"zero"
  return pat(c,xs)
}
export const fromFold=(k:string)=>[...data.keys()].find(d=>k=="fold"+stem(d)||smallFolds.get(d)==k||d==char&&k=="foldChar")
const header=()=>[common(),"from safe.Trivial use plain, opt",usesSupport(),"from Prim.Native.Nat use suc, zero",
  "from Prim.Native.Char use char","from Prim.Native.String use [] as []ˢ, ◌∷◌ as ◌∷ˢ◌",
  "use safe.Small as S"].join("\n")
export function operations(){
  const out=[historyDefinitions().replaceAll("abbrev tab","abbrev pub tab")]
  for(const [k,{params,ty,fields,rhs}] of tab){
    const vs=ids(fields.length,"w")
    const args=params.length?"("+params.join(" ")+" : Type 0) → ":""
    out.push("abbrev pub v"+k+" : "+args+fields.map(f=>f+" → ").join("")+ty,
      ["v"+k,...params,...vs,"=",rhs].join(" "),"")
  }
  return clean(header().replace("from safe.Trivial use plain, opt","")+"\n"+out.join("\n"))
}

export function introLaw(k:string){
  const {shape:t,params,fields}=tab.get(k)!
  const v=app("v"+k,params)
  let raw=k=="madeR"||k=="startR"||k=="makeState_tvar"||k=="makeVerbs_identity"
  const sig="pub p"+k+" : "+lbind+tyBind(params)+" → "+goal(t,v,raw)
  const lhs="p"+k+" L"+tyNames(params)
  let n=0,r=t
  while(r[0]=="→"){r=r[2];n++}
  if(k.startsWith("get"))n=1
  const args=ids(n),hs=ids(n,"hp")
  let rhs=groupOf(hs)
  if(k=="fst"||k=="snd")rhs="hp0."+(k=="fst"?0:1)
  else if(k.startsWith("field"))rhs="hp0."+k.split("_").at(-1)
  else if(k.startsWith("get")){
    const fs=records.get(head(t[1]))!
    const i=fs.findIndex(f=>k=="get"+stem(head(t[1]))+"_"+f.key)
    if(i<0)throw Error(k)
    rhs="hp0"+pr(fs.length,i)
  }
  const auto=free(t,v,raw)
  return [sig,lhs+" = "+(auto??abstraction(bind(args),rhs)),""].join("\n")
}
function foldLaw(k:string,d:string){
  const {shape:t,params}=tab.get(k)!
  const ds=data.get(d)!,ps=ids(ds.length)
  const base="p"+k+" L"+tyNames(params)
  const f=base+" "+bind(ps).join(" ")
  const raw=d==ref||d==j("State.Var")
  const out=["pub p"+k+" : "+lbind+tyBind(params)+" → "+goal(t,app("v"+k,params),raw)]
  if(d==char)return out[0]+"\n"+f+" (char n ok) hx = hp0 n tt\n"
  for(const [i,c] of ds.entries()){
    const {raw:types,vs}=fields(c)
    const xs=ids(types.length,"v")
    const args:string[]=[]
    for(const x of vs){
      const m=Number(x.slice(1)),a=xs[m],z=types[m]
      const h=free(z,a,d==j("State.Var")||d==ref)??("hx"+pr(xs.length,m))
      if(x[0]=="v")args.push(a,h)
      else if(head(z)!=d&&z[0]!="→")args.push("tt","tt")
      else {
        const op=app("v"+k,[...params,...ps])
        if(z[0]=="→")args.push("(λ w. "+op+" ("+a+" w))","(λ w hw. "+f+" ("+a+" w) ("+h+" w hw))")
        else args.push(app(op,[a]),app(f,[a,h]))
      }
    }
    const e=f+" "+patterns(d,c.key,xs)+" hx = hp"+i
    out.push(e+(args.length?" "+args.join(" "):""))
  }
  return out.join("\n")+"\n"
}
function used(){
  return "from safe.Ops use "+[...tab.keys()].map(k=>"v"+k).join(", ")
}
export function laws(){
  const out:string[]=[]
  for(const [k,v] of tab){
    if(v.fields.length||k.startsWith("matrix")||k.startsWith("tabulate"))continue
    const d=fromFold(k)
    out.push(d?foldLaw(k,d):introLaw(k))
  }
  return clean([header(),used(),"",...out].join("\n"))
}
