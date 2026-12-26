// At an application we give the function's law the argument and its proof.
// A variable carries its proof in the local context. This is the whole rule
// for lambda terms. The structural constants have certificates in laws.ts.
import {T,list,option,arr} from "./core"
import {type} from "./types"
import {pred,par,groupOf} from "./support"
import {ids,abstraction} from "./alphabet"

export const bind=(ns:string[])=>ns.flatMap(n=>[n,"h"+n])
export const goal=(t:T,v:string,raw=false)=>pred(t,raw)+" "+par(v)
export const lbind="(L : Jjulia_State.Ref → Type 0)"
export const tyBind=(ts:string[])=>ts.map(a=>" ("+a+" : Type 0) (P"+a+" : "+a+" → Type 0)").join("")
export const tyNames=(ts:string[])=>ts.map(a=>" "+a+" P"+a).join("")
export const app=(e:string,args:string[])=>args.length?"("+[e,...args].join(" ")+")":e
export function easy(t:T,raw=false):string|undefined{
  if(t[0]=="→"){
    const r=easy(t[2],raw)
    return r?app("constant",[pred(t[1],raw),pred(t[2],raw),r]):undefined
  }
  if(t[0]==list||t[0]==option){
    const r=easy(t[1],raw)
    return r?app(t[0]==list?"plain":"opt",[pred(t[1],raw),r]):undefined
  }
  if(t[0]=="×"){
    const rs=arr(t).slice(1).map(x=>easy(x,raw))
    if(rs.every(Boolean))return "(λ (z : "+type(t)+"). "+groupOf(rs.map((r,i)=>r=="(λ _. tt)"?"tt":r+" z."+i))+")"
  }
  if(pred(t,raw).startsWith("(Any "))return "(λ _. tt)"
}
export function free(t:T,v:string,raw=false){
  let n=0,r=t
  while(r[0]=="→"){n++;r=r[2]}
  const f=easy(r,raw)
  if(!f)return
  if(r[0]=="×"&&arr(r).slice(1).every(t=>easy(t,raw)=="(λ _. tt)"))return "("+abstraction(bind(ids(n,"a")),groupOf(arr(r).slice(1).map(()=>"tt")))+")"
  if(f=="(λ _. tt)")return n?"("+abstraction(bind(ids(n,"a")),"tt")+")":"tt"
  const value="(let wholeValue : "+type(t)+" = "+v+" in wholeValue)"
  const checked="(let proveFree : (z : "+type(r)+") → "+pred(r,raw)+" z = "+f+" in proveFree)"
  return "("+abstraction(bind(ids(n,"a")),checked+" "+app(value,ids(n,"a")))+")"
}
export const utilities="from safe.Trivial use plain, opt, constant"
