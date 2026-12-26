// Run from the repository root with Bun. Linux x86-64, official rc1 binary.
import {join} from "node:path";
const mode = process.argv[2];
if (!["ir","run","min"].includes(mode!)) throw Error("choose ir, run or min");
const min = mode==="min";
const work = process.env.EVAL_WORK!;
if (!work) throw Error("set EVAL_WORK to an existing scratch directory");
const source = process.env.JULIA_SRC; if (!source) throw Error("set JULIA_SRC to the source of Julia 1.14.0-rc1");
const base = join(source, "base");
const home = process.env.JULIA_HOME ?? join(process.env.HOME!, ".local/opt/julia-1.14.0-rc1");
const lib = join(home, "lib/julia/libjulia-internal.so");
const driver = (await Bun.file(join(base,"Base_compiler.jl")).text()).split('\n');
const stop = driver.indexOf('include("float.jl")');
if (stop < 0) throw Error("no stop");
const prefix = join(work, "prefix.jl");
await Bun.write(prefix, driver.slice(0,stop+1).join("\n")+"\nend\n");

function output(cmd: string[]) {
    const r = Bun.spawnSync(cmd);
    if (r.exitCode) throw Error(r.stderr.toString());
    return r.stdout.toString();
}
const syms = new Map([...output(["nm",lib]).matchAll(/^([a-f0-9]+) [tT] (\S+)$/gm)]
    .map(m=>[m[2]!,parseInt(m[1]!,16)]));
const ret = [...output(["objdump","-d","--disassemble=jl_parse_eval_all",lib])
    .matchAll(/^\s*([0-9a-f]+):\s+c3\s+ret\b/gm)];
if (ret.length !== 1) throw Error("expected one normal exit");
const offset = parseInt(ret[0]![1]!,16)-syms.get("jl_parse_eval_all")!;
let script = `set pagination off
set confirm off
set debuginfod enabled off
set disable-randomization off
set breakpoint pending on
set breakpoint always-inserted on
handle SIGSEGV nostop noprint pass
tbreak ijl_load
run
`;
function watch(sym:string, code:string) {
    script += `break *${sym}
commands
silent
${code}
continue
end
`;
}
// jl_parse_eval_all(module,text,filename), String payload after the length.
const reset = min ? "\nenable" : "";
watch("jl_parse_eval_all", 'printf "@open %s\\n", (char*)$rdx+8'+reset);
watch("(char*)jl_parse_eval_all+"+offset, 'printf "@close\\n"'+reset);
const loc = (tag:string) => `printf "@${tag} %s %d\\n", *(char**)&jl_filename, *(int*)&jl_lineno`;
if (process.argv[2] === "ir") watch("ijl_lower",loc("lower"));
watch("ijl_module_public",'printf "@surface %d\\n", $ecx');
if (process.argv[2]==="ir") {
    // jl_eval_thunk(module, CodeInfo*, fast). The first field is the statement array.
    watch("ijl_eval_thunk",loc("thunk")+'\ncall (void)jl_(*(void**)$rsi)');
    // jl_method_def takes either lowered CodeInfo or an expression.
    watch("ijl_method_def",loc("method")+'\ncall (void)jl_((void*)$rdx)');
} else {
    for (const name of syms.keys()) {
        if (!name.startsWith("jl_f_") || name==="jl_f_new_module") continue;
        const tag = name.slice(5);
        watch(name, tag==="intrinsic_call" ?
           'printf "@intr %u %s %d\\n", *(unsigned*)$rdi, *(char**)&jl_filename, *(int*)&jl_lineno' : loc("builtin "+tag)+(min ? "\ndisable $_hit_bpnum" : ""));
    }
}
if (mode==="run") {
    const source = ["boot.jl","optimized_generics.jl",...driver.slice(0,stop+1)
        .flatMap(l=>l.match(/^include\("(.+)"\)/)?.slice(1) ?? [])];
    const c = new Set<string>(["jl_symbol_n"]); // boot.jl:855 constructs :foreigncall directly
    for (const f of [prefix,...source.map(f=>join(base,f))]) {
        for (const m of (await Bun.file(f).text()).matchAll(/ccall\(\s*:(jl_\w+)/g)) c.add(m[1]!);
    }
    // Only JIT callers of the foreign entries count. C runtime internals share the same symbols.
    const lo = Math.min(...syms.values()), hi = Math.max(...syms.values()) + 4096;
    script += `set $origin = (char*)ijl_load - ${syms.get("ijl_load")}\n`;
    for (const name of c) {
        const target = syms.has("i"+name) ? "i"+name : name;
        if (!syms.has(target)) { console.log("no local symbol",name); continue; }
        watch(target,`if *(char**)$rsp < $origin+${lo} || *(char**)$rsp > $origin+${hi}
${loc("foreign "+name)}
info symbol *(void**)$rsp
end`);
    }
    watch("ijl_load_and_lookup",'printf "@lookup %s\\n", (char*)$rsi');
}
script += "continue\n";
const file = join(work, process.argv[2] ?? "run");
await Bun.write(file+".gdb",script);
const r = Bun.spawn(["gdb","-nx","-batch","-x",file+".gdb","--args",join(home,"bin/julia"),
    "-O1","--startup-file=no","--threads=1","-C","x86-64",...(min ? ["--compile=min"] : []),"--output-ji",file+".ji",prefix],
    {cwd:base,stdout:"inherit",stderr:"inherit"});
if (await r.exited) throw Error("gdb failed");
