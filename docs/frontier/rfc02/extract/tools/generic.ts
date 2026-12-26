// A polymorphic choice can lend the selected input. A polymorphic
// stop never constructs an element of the unknown result type.
import {eq,rows,source} from "./source"
import {use,emit} from "./lower"

export function selection(mod:string,fn:string){
  const src=source(mod)
  if(!src.includes("abbrev pub "+fn+" : Bool → A → A → A"))throw Error("not a selection")
  const arms=[...src.matchAll(new RegExp("^ +"+fn+" (true|false) (\\w+) (\\w+) = (\\w+)$","gm"))]
  if(arms.length!==2)throw Error("selection cases")
  const parts=arms.map(([,tag,x,y,z])=>{
    if(z!==x&&z!==y)throw Error("selection body")
    return tag+" => "+(z===x?"left":"right")+","
  })
  return emit("select<'a, A>","b: bool, left: &'a A, right: &'a A","&'a A",
    "result.now ≡ "+use(mod)+"."+fn+" b left.now right.now",
    "match b { "+parts.join(" ")+" }")
}

export function stringStop(mod:string,fn:string){
  const r=rows(mod,fn)[0],body=eq(r.rhs)
  const reason=body.args[0],encoded=reason.args[0]
  if(body.op!=="stop"||encoded.op!=="bytes"||encoded.args[0].op!==eq(r.lhs).args[0].op)
    throw Error("not a stop on bytes")
  const variant=reason.op[0].toUpperCase()+reason.op.slice(1)
  const verbs=use("Verbs"),state=use("State")
  return emit("stop_"+fn+"<A>","text: &str","Got<A>",
    "result ≡ "+verbs+".stopped ("+state+"."+reason.op+" text.now) }\n"+
    "    ensures meaning { (x : "+use("Prim.Native.String")+".String) → text.now ≡ "+use("text.TextBytes")+
    ".bytes x → (me : _) (s : _) → (result, s) ≡ "+verbs+".perform me ("+use(mod)+"."+fn+" x) s",
    "Got::Stopped(Stop::"+variant+"(text.as_bytes().to_vec()))")
}
