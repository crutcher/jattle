import { image, julia, kernel, run, work } from "./inventory";
export function stable() {
    let pass = true;
    for (const name of ["worlds","inference"]) {
        const file = import.meta.dir+"/"+name+".jl";
        const native = run([...julia,file]);
        const p = Bun.spawnSync([kernel,image,"run",file,"--stats","--limit","240000000"]);
        const seen = p.stdout.toString().trimEnd().split("\n");
        console.log(name,{native,seen,exit:p.exitCode});
        if (!p.success || native.length !== 2 || native[0] !== native[1] ||
            JSON.stringify(native)!==JSON.stringify(seen)) pass = false;
    }
    return pass;
}
if (import.meta.main) {
    console.log("world control passed",stable());
    console.log("native equality controls",run([...julia,import.meta.dir+"/objects.jl"]));
    const src = await Bun.file(import.meta.dir+"/sequence.jl").text();
    const unchanged = src.replace(/^Base.include_string.*$/m,"nothing");
    for (const [label,body] of [
        ["replacement",src],
        ["reverse",src.replace("(a, b, a, b)","(b, a, b, a)")],
        ["unchanged",unchanged],
        ["unchanged-reverse",unchanged.replace("(a, b, a, b)","(b, a, b, a)")],
        ["cached","nothing\nprintln(typeof(map(esc, Any[])))\n"],
        ["invalidated",'ccall(:verne_include, Any, (Any, Any, Any), Base, "negate(x) = -x", "int.jl")\nprintln(typeof(map(esc, Any[])))\n']
    ]) {
        const file = work+"/control-"+label+".jl";
        await Bun.write(file,body);
        console.log(label,run([kernel,image,"run",file,"--stats","--limit","240000000"]));
    }
}
