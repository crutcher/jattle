// The caller is an ordinary Main program here. Also ask rc1 what it lowered.
import { image, julia, kernel, run, work } from "./inventory";
const examples = [
    ["power", "x^-1", "x = 2.0"],
    ["keyword", "range(1, length=x)", "x = 2"],
    ["broadcast", "x .// 2", "x = 1"]
];

export async function examplesOfDifferences() {
    for (const [name,expr,input] of examples) {
        const file = work+"/example-"+name+".jl";
        const source = `f(x) = ${expr}\n${input}\nprintln(f(x))\n`;
        await Bun.write(file,source);
        const reference = run([...julia,file]).join("\n");
        const original = run([kernel,image,"run",file,"--limit","40000000"]).join("\n");
        if (reference !== original) throw new Error("control disagrees in "+file);
        const p = Bun.spawnSync([kernel,image,"run",file,"--ours","--show","--trace","--limit","2000000"]);
        const trace = p.stderr.toString();
        await Bun.write(file+".log",trace);
        console.log(name,source,"rc1 and image",reference, "Verne",p.exitCode,p.stdout.toString(),
            trace.split("\n").filter(l=>/throw |\.1 = |literal_pow|\.\/\/|kwcall/.test(l)).slice(0,5));
        console.log(run([...julia,"-e",`println(Meta.lower(Main, :(${expr})))`]).join("\n"));
    }
}
if (import.meta.main) await examplesOfDifferences();
