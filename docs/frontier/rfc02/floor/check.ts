// Run from the repository root. All generated scratch data stays in EVAL_WORK.
import {join} from "node:path";
const here=import.meta.dir, work=process.env.EVAL_WORK!;
if (!work) throw Error("set EVAL_WORK to an existing scratch directory");
const source = process.env.JULIA_SRC; if (!source) throw Error("set JULIA_SRC to the source of Julia 1.14.0-rc1");
const base=join(source,"base");
const julia=[join(process.env.JULIA_HOME ?? join(process.env.HOME!, ".local/opt/julia-1.14.0-rc1"),"bin/julia"),
    "-O1","--startup-file=no","--threads=1","-C","x86-64"];
const coldEnd='no compiler is available to write the image';
function check(ok:unknown, where:string): asserts ok {
    if (!ok) throw Error(where);
}
function execute(cmd:string[], cold=false) {
    const r=Bun.spawnSync(cmd,{cwd:cold?base:process.cwd()});
    check(cold ? r.exitCode===1 && r.stderr.toString().includes(coldEnd) : !r.exitCode,
        cmd.join(" ")+"\n"+r.stderr.toString().slice(0,600));
    return r.stdout.toString();
}
const text = (f:string)=>Bun.file(join(here,f)).text();
const rows = async (f:string)=>(await text(f)).trimEnd().split("\n").map(l=>l.split("\t"));
async function match(f:string, output:string) {
    check(await text(f)===output, "different "+f);
}

let total=0;
const calls=new Map<string,number>();
for (const filename of [...new Bun.Glob("*.jl").scanSync(join(here,"calls"))].sort()) {
    const cold=filename==="bootstrap.jl";
    const args=cold ? ["--output-ji",join(work,"cold.ji")] : [];
    const transcript=execute([...julia,...args,join(here,"calls",filename)],cold);
    await match("calls/"+filename.replace(/jl$/,"out"),transcript);
    for (const line of transcript.trimEnd().split("\n")) {
        const key=line.split("\t")[0]!;
        calls.set(key,(calls.get(key)??0)+1);
        total++;
    }
}
console.log(total,"matching stdout lines");
const products=["counts.tsv","floor.tsv","order.tsv","load.tsv"];
const before = await Promise.all(products.map(text));
if (process.argv.includes("--trace") || process.argv.includes("--logs")) {
    await Bun.write(join(work,"names.tsv"),execute([...julia,join(here,"names.jl")]));
    if (process.argv.includes("--trace")) {
        for (const mode of ["ir","run","min"]) {
            console.log("Tracing",mode);
            // Keep Julia's stderr and GDB's stdout in order on one descriptor.
            const log=join(work,mode+".log");
            const r=Bun.spawn(["bash","-c",'exec "$@" > "$TRACE_LOG" 2>&1',
                "trace","bun",join(here,"trace.ts"),mode],{env:{...process.env,TRACE_LOG:log}});
            check(await r.exited===0,log);
        }
    }
    console.log(execute(["bun",join(here,"floor.ts")]).trim());
}
console.log(execute(["bun",join(here,"load.ts")]).trim());
for (const [i,f] of products.entries()) await match(f,before[i]!);
const floor=(await rows("floor.tsv")).slice(1);
const load=(await rows("load.tsv")).slice(1);
const keys = new Set(load.map(r=>r[0]));
const pairs=new Set<string>();
for (const [file,key,,lower,runs,deferred,top,body,hit,min,extra] of floor) {
    const id=file+" "+key;
    check(!pairs.has(id),id);
    pairs.add(id);
    check(+lower! === +(top!=="-" || body!=="-"),id);
    check(+runs! === +(hit!=="-" || min!=="-" || extra!=="-"),id);
    check(+deferred! === +(body!=="-" && runs==="0"),id);
    if (runs==="1") check(keys.has(key),id);
}
const seen = new Set<string>();
for (const [file,n,added] of (await rows("order.tsv")).slice(1)) {
    if (added!=="-") for (const key of added!.split(" ")) {
        check(!seen.has(key) && floor.some(r=>r[0]===file && r[1]===key && r[4]==="1" && r[11]===file),key);
        seen.add(key);
    }
    check(+n! === seen.size,file!);
}
for (const r of load) check(seen.has(r[0]!) && calls.get(r[0]!)!>=3,r[0]!);
for (const [file,...values] of (await rows("counts.tsv")).slice(1)) {
    const f=floor.filter(r=>r[0]===file);
    for (const i of [0,1,2]) check(f.filter(r=>r[i+3]==="1").length===+values[i]!,file!);
}
console.log("Checked counts, coverage, order and joined table");
