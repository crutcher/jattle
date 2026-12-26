// Course-of-values induction. Each history contains the argument and,
// for every recursive field, both its result and its smaller history.
// Follow the very same products for their proofs.
import {T,head,nat,list,data} from "./core"
import {type} from "./types"
import {ids,fields,group,tab} from "./alphabet"
import {families,hist,below,match} from "./history"
import {prod,groupOf,pr,pred,common,usesSupport} from "./support"
import {bind,lbind,app,goal,tyBind,tyNames} from "./logical"
import {patterns} from "./laws"
import {clean} from "./modules"
export function tables(){
  const out:string[]=[],uses:string[]=[]
  for(const start of families){
    const ds=group(start),rs=ids(ds.length,"R"),as=start==list?["A",...rs]:rs
    const more=as.join(" "),ps=ids(ds.length),cts=as.map(a=>"P"+a).join(" ")
    const fixed="L "+tyNames(as).trim()+" "+bind(ps).join(" ")
    const typs=as.map(a=>"{"+a+" : Type 0}").join(" ")+" → "
    const prms=as.map(a=>"(P"+a+" : "+a+" → Type 0)").join(" ")
    const object=(d:string):T=>d==list?[d,"A"]:d
    const t=(d:string)=>type(object(d))
    const pre=ds.length>1?"  ":""
    const h=(d:string)=>hist(d)+" "+more
    const ch=(d:string)=>below(d)+" "+more
    const check=(d:string)=>"Checks"+hist(d)+" L "+cts
    const tree=(d:string)=>"tree"+hist(d)+" "+more+" "+ps.join(" ")
    const trP=(d:string)=>"treeProof"+hist(d)+" "+fixed
    const branches=ds.map((d,i)=>"("+h(d)+" → "+rs[i]+")")
    const args=ds.map((d,i)=>"(p"+i+" : "+branches[i]+") → ("+"hp"+i+" : "+pred(["→",[hist(d),...as],rs[i]])+" p"+i+") → ").join("")
    const cases:string[]=[],steps:string[]=[],proofs:string[]=[]
    for(const d of ds)for(const c of data.get(d)!){
      const info=fields(c),us:string[]=[],ts:string[]=[],hs:string[]=[]
      for(const [i,x] of info.raw.entries()){
        const k=head(x),j=ds.indexOf(k)
        if(j<0)continue
        const offset=ts.length
        ts.push("P"+rs[j]+" b."+offset,"h"+i+" b."+(offset+1))
        us.push("p"+j+" (v"+i+", h"+i+")","h"+i)
        const pv=d==nat?"tt":"hx"+pr(info.raw.length,i)
        const sub=app(tree(k),["v"+i])
        const safe=app(trP(k),["v"+i,pv])
        hs.push("hp"+j+" (v"+i+", "+sub+") ("+pv+", "+safe+")",safe)
      }
      const pat=patterns(d,c.key,info.pat)
      cases.push(pat+" ↦ λ b. "+prod(ts))
      steps.push(pat+" ↦ "+groupOf(us))
      proofs.push(pre+trP(d)+" "+patterns(d,c.key,ids(info.raw.length,"v"))+" hx = "+groupOf(hs))
    }
    for(const d of ds){
      uses.push(hist(d),below(d))
      out.push("abbrev pub Checks"+hist(d)+" : "+typs+lbind+" "+prms+" (x : "+t(d)+") → "+ch(d)+" x → Type 0",
        "Checks"+hist(d)+" "+as.map(x=>"{"+x+"}").join(" ")+" L "+cts+" x = "+match("x",ds.map(e=>"(λ y. "+ch(e)+" y → Type 0)"),cases),"",
        "abbrev pub P"+hist(d)+" : "+typs+lbind+" "+prms+" → "+h(d)+" → Type 0",
        "P"+hist(d)+" L "+cts+" z = "+pred(object(d))+" z.0 × "+check(d)+" z.0 z.1","",
        "abbrev tree"+hist(d)+" : ("+more+" : Type 0) → "+branches.join(" → ")+" → (x : "+t(d)+") → "+ch(d)+" x",
        tree(d)+" x = "+match("x",ds.map(e=>"(λ y. "+ch(e)+" y)"),steps),"")
    }
    if(pre)out.push("mutual")
    for(const d of ds)out.push(pre+"treeProof"+hist(d)+" : "+lbind+tyBind(as)+" → "+args+"(x : "+t(d)+") → "+pred(object(d))+" x → "+check(d)+" x ("+tree(d)+" x)",...proofs.filter(l=>l.startsWith(pre+trP(d)+" ")))
    out.push("")
    for(const [i,d] of ds.entries()){
      const k="tabulate"+hist(d).slice(7)
      if(!tab.has(k))continue
      uses.push("v"+k)
      const z=tab.get(k)!
      const args=z.params
      out.push("pub p"+k+" : "+lbind+tyBind(args)+" → "+goal(z.shape,app("v"+k,args)),
        "p"+k+" "+fixed+" x hx = hp"+i+" (x, "+tree(d)+" x) (hx, "+trP(d)+" x hx)","")
    }
  }
  return clean([common(),"from Prim.Native.Nat use suc, zero",usesSupport(),"from safe.Ops use "+uses.join(", "),"",...out].join("\n"))
}
