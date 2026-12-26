// Read three traces of the same prefix. A mention alone does not imply execution.
import {join} from "node:path";
const work = process.env.EVAL_WORK!, out = import.meta.dir;
async function rows(path:string) {
    return (await Bun.file(path).text()).trimEnd().split("\n").map(line=>line.split("\t"));
}
const def = new Map((await rows(join(out,"../definition/table.tsv"))).slice(1)
    .map((r,i)=>[r[0]!.replace(/^ijl_/,"jl_"),{kind:r[1]!,sig:r[2]!,row:r[10]!,line:i+2}]));
const main = new Map((await rows("crates/verne/eval/builtins.tsv")).slice(1)
    .map((r,i)=>[r[0]!,i+2]));
const ids = new Map<string,string>(), refs = new Map<string,string>();
for (const [ref,key,id] of await rows(join(work,"names.tsv"))) {
    refs.set(ref!,key!);
    if (id!=="-") ids.set(id!,key!);
}
const driver = "Base_compiler.jl";
const normalize = (s:string)=>s.endsWith("prefix.jl") ? driver : s;
const files = new Map<string,FileData>();
type Hits = Map<string,string>;
class FileData {
    top: Hits = new Map();
    body: Hits = new Map();
    run: Hits = new Map();
    min: Hits = new Map();
    inferred: Hits = new Map();
    lower = 0;
    thunks = 0;
    methods = 0;
    pub = 0;
    exp = 0;
}
const first = new Map<string,string>();
const segments: {file:string,names:Set<string>}[] = [];
let segment = -1;
function add(s:Hits,name:string,where:string) {
    if (!s.has(name)) s.set(name,where);
}
function need(file:string,name:string,where:string,guess=false) {
    const d = files.get(file)!;
    if (guess) add(d.inferred,name,where);
    else add(d.run,name,where);
    segments[segment]!.names.add(name);
}

// The debug printer emits Core.:(===) and :(:foo), plus one statement per line.
// Drop literal strings, quoted syntax and nested CodeInfo. The latter is logged
// separately when the runtime installs a method or enters a nested thunk.
function scan(source:string, dest:Hits, site:string) {
    let ir = source.replace(/"(?:\\.|[^"\\])*"/g,'""')
        .replace(/^  Expr\(:copyast, .*$/gm,"  literal,")
        .replace(/\bquote .+? end(?=[,)\]])/g,"")
        .replace(/\.:\((===|<:)\)/g,".$1");
    if (ir.startsWith("Core.CodeInfo(code=")) ir = ir.slice(19).split("debuginfo=Core.DebugInfo")[0]!;
    ir = ir.replace(/Core\.CodeInfo\(code=[\s\S]*?inlining_cost=0x[0-9a-f]+\)/g,"");
    for (const m of ir.matchAll(/\b((?:Base|Core)(?:\.\w+)?\.(?:\w+!?|===|<:))(?![!\w.])/g)) {
        const key = refs.get(m[1]!);
        if (key) add(dest,key,site);
    }
    // A qualified access lowers as a load of Core or Intrinsics followed by
    // getproperty(%n, :name). Only resolve when the receiver is that module.
    const statements = ir.split("\n  ");
    // Three closure bodies arrive as :lambda with a single-line :block.
    if (ir.startsWith("Expr(:lambda,")) {
        for (const m of ir.matchAll(/Core\.Core, Expr\(:call, Core\.getproperty, SSAValue\(\d+\), :\(:(\w+!?)\)/g)) {
            const key=refs.get("Core."+m[1]);
            if (key) add(dest,key,site);
        }
    }
    function moduleOf(i:number):string|undefined {
        const value = statements[i] ?? "";
        const direct = value.match(/^(?:Base|Core)(?:\.\w+)?\.(Core|Intrinsics),$/)?.[1];
        if (direct) return direct;
        const parent = value.match(/\.getproperty, SSAValue\((\d+)\), :\(:Intrinsics\)\),$/);
        if (parent && +parent[1]! < i && moduleOf(+parent[1]!)==="Core") return "Intrinsics";
    }
    for (const m of ir.matchAll(/\.getproperty, SSAValue\((\d+)\), :\(:(\w+!?)\)/g)) {
        const mod = moduleOf(+m[1]!);
        if (mod) {
            const key = refs.get((mod==="Core" ? "Core." : "Core.Intrinsics.")+m[2]);
            if (key) add(dest,key,site);
        }
    }
    for (const m of ir.matchAll(/Expr\(:(foreigncall|foreignglobal), :\(:(\w+)\)/g))
        add(dest,m[1]==="foreignglobal" ? "cglobal" : m[2]!,site);
}

async function trace(mode:string) {
    segment = -1;
    function enter(file:string) {
        if (mode==="ir") return;
        segment++;
        if (mode==="run") segments.push({file,names:new Set()});
        if (segments[segment]?.file!==file) throw Error("different load order");
    }
    const raw = await Bun.file(join(work,mode+".log")).text();
    if (!raw.includes('no compiler is available to write the image') || raw.includes("Error in sourced command file")
        || raw.includes("no local symbol"))
        throw Error("expected normal end of prefix in "+mode);
    const stack:string[] = [], order:string[] = [];
    for (const record of raw.split(/^@(?=open |close|lower |thunk |method |surface |builtin |intr |foreign |lookup )/m).slice(1)) {
        const cut = record.indexOf("\n");
        const [op,a,b,c] = record.slice(0,cut).split(" ");
        const rest = record.slice(cut+1);
        if (op==="open") {
            const file = normalize(a!);
            if (mode==="ir") files.set(file,new FileData());
            stack.push(file);
            order.push(file);
            enter(file);
            continue;
        }
        if (op==="close") {
            if (!stack.pop()) throw Error("unexpected close");
            if (stack.length) enter(stack.at(-1)!);
            continue;
        }
        const file = stack.at(-1);
        if (!file) continue;
        const d = files.get(file)!;
        if (mode==="ir") {
            const site = normalize(a!)+":"+b;
            if (op==="lower") d.lower++;
            if (op==="thunk") { d.thunks++; scan(rest,d.top,site); }
            if (op==="method") { d.methods++; scan(rest,d.body,site); }
            if (op==="surface") { if (+a!) d.exp++; else d.pub++; }
            continue;
        }
        if (op==="surface") continue;
        if (op==="lookup") throw Error("review symbol lookup "+a);
        if (op==="foreign" && !rest.startsWith("No symbol matches")) continue;
        const key = op==="intr" ? ids.get(a!) :
            a==="is" ? "egal" : a==="issubtype" ? "subtype" : a;
        if (!key) throw Error("unknown call "+a);
        const site = normalize(b!)+":"+c;
        if (mode==="min") {
            add(d.min,key,site);
            segments[segment]!.names.add(key);
            continue;
        }
        need(file,key,site);
        // These ccall targets compile to address arithmetic (ccall.cpp:2005–2026).
        if (key==="jl_uv_puts" || key==="jl_symbol_n") {
            need(file,"jl_string_ptr",key==="jl_uv_puts" ? "boot.jl:987" : "boot.jl:862",true);
            need(file,"sizeof",key==="jl_uv_puts" ? "boot.jl:986" : "boot.jl:862",true);
        }
        if (key==="jl_uv_flush") need(file,"cglobal","boot.jl:976",true);
        if (key==="jl_resolve_typegroup") need(file,"_svec_len","boot.jl:399",true);
        // These default constructors have fields. For each name _is_all_underscore
        // reads the symbol bytes. Zero-field types bypass the loop.
        if (key==="jl_get_fieldtypes" && [driver,"generator.jl","runtime_internals.jl",
            "options.jl","expr.jl","error.jl"].includes(file))
            need(file,"jl_symbol_name","essentials.jl:1363,1395-1396",true);
    }
    if (stack.length || order.at(-1)!=="float.jl" || order.join()!==[...files.keys()].join())
        throw Error("file boundaries differ");
}
await trace("ir");
await trace("run");
await trace("min");
const stages = [["file","through","added"]];
for (const {file,names} of segments) {
    const added = [...names].filter(name=>!first.has(name)).sort();
    for (const name of added) first.set(name,file);
    if (added.length || (file!==driver && file!=="boot.jl"))
        stages.push([file,String(first.size),added.join(" ")||"-"]);
}

const lines = [["file","name","kind","lower","load","method_only","thunk_ref","body_ref","hit","min_hit","inferred","first_load","definition","main_builtin"]];
const counts = [["file","lower","load","method_only","thunk_refs","hits","lower_calls","thunks","methods","exports","public"]];
const location = (name:string) => {
    const item=def.get(name);
    return item ? item.line+"/"+item.row : "-";
};
for (const [file,d] of files) {
    const all = new Set([...d.top.keys(),...d.body.keys()]);
    const hits = new Set([...d.run.keys(),...d.min.keys()]);
    const run = new Set([...hits,...d.inferred.keys()]);
    const deferred = [...d.body.keys()].filter(n=>!run.has(n));
    for (const name of [...new Set([...all,...run])].sort()) {
        const kind = def.get(name)?.kind ?? "foreign";
        lines.push([file,name,kind,+all.has(name),+run.has(name),+deferred.includes(name),
            d.top.get(name),d.body.get(name),d.run.get(name),d.min.get(name),d.inferred.get(name),
            first.get(name),location(name),main.get(name)].map(x=>String(x??"-")));
    }
    counts.push([file,all.size,run.size,deferred.length,d.top.size,hits.size,d.lower,d.thunks,d.methods,d.exp,d.pub].map(String));
}
function save(file:string,data:string[][]) {
    return Bun.write(join(out,file),data.map(r=>r.join("\t")+"\n").join(""));
}
await save("floor.tsv",lines);
await save("counts.tsv",counts);
await save("order.tsv",stages);
console.log(lines.length-1,"rows,",first.size,"load names");
