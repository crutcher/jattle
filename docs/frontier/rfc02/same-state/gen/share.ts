// Repeated default arms are common in the compiler's clause matrices.
// Lift a repeated subtree to a function of just the variables it reads.
// The checker compares each use with the original function by conversion.
import {show,T,fn} from "./core"
import {Node,node,lams,apply} from "./quote"
type Piece={x:Node,kids:Piece[],id:number,free:Map<number,T>,count:number,weight:number,link?:string}
export function share(x:Node,make:(n:number,v:Node)=>string){
  const pieces=new Map<string,Piece>()
  function visit(x:Node):Piece{
    const kids=x.kids.map(visit)
    const key=[x.label,show(x.t),show(x.params),...kids.map(k=>k.id)].join("|")
    if(pieces.has(key))return pieces.get(key)!
    const free=new Map<number,T>()
    const p:Piece={x,kids,id:pieces.size,free,count:0,weight:0}
    if(x.label.startsWith("#"))free.set(+x.label.slice(1),x.t)
    const shift=x.label=="lam"?1:0
    for(const k of kids){
      k.count++
      for(const [i,t] of k.free)if(i>=shift)free.set(i-shift,t)
    }
    pieces.set(key,p)
    return p
  }
  function copy(p:Piece,depth=0,vars?:number[]):Node{
    const ren=(i:number)=>i<depth||!vars?i:depth+vars.indexOf(i-depth)
    if(p.link){
      const ts=[...p.free.values()].reverse()
      let e=node(p.link,fn(ts,p.x.t))
      for(const [i,t] of [...p.free].reverse())e=apply(e,node("#"+ren(i),t))
      return e
    }
    const l=p.x.label
    if(l.startsWith("#"))return node("#"+ren(+l.slice(1)),p.x.t)
    return {...p.x,kids:p.kids.map(k=>copy(k,depth+(l=="lam"?1:0),vars))}
  }
  const root=visit(x)
  if(root.x.kids.length==0)return x
  for(const p of pieces.values()){
    p.weight=1+p.kids.reduce((s,k)=>s+k.weight,0)
    if(p==root||p.free.size>12)continue
    if(p.count>1&&p.weight>12+p.free.size*3||p.weight>380&&p.x.label=="lam"){
      const z=lams([...p.free.values()].reverse(),copy(p,0,[...p.free.keys()]))
      p.link=make(p.id,z)
      p.weight=1+2*p.free.size
    }
  }
  return copy(root)
}
