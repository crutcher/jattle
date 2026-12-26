// Join the measured load set, source notes, implementation crosswalk and transcripts.
import {join} from "node:path";
const root = import.meta.dir;
async function rows(path:string) {
    return (await Bun.file(join(root,path)).text()).trimEnd().split("\n").map(l=>l.split("\t"));
}
const def = new Map((await rows("../definition/table.tsv")).slice(1).map(r=>[r[0]!.replace(/^ijl_/,"jl_"),r]));
const selected = new Map<string,string[]>();
for (const r of (await rows("floor.tsv")).slice(1)) if (r[4]==="1") selected.set(r[1]!,r);
const notes = new Map<string,string[]>();
for (const sheet of ["bindings","core","io","memory","runtime","types"]) {
    for (const [key,...r] of await rows("notes/"+sheet+".tsv")) {
        if (notes.has(key!) || r.length!==3) throw Error("bad note "+key);
        notes.set(key!,r);
    }
}
const foreign = new Map((await rows("notes/foreign.tsv")).map(([name,...r])=>[name!,r]));
const samples = new Map<string,string[]>(), files = new Map<string,string>();
for (const sheet of ["bootstrap","bindings","bits","core","io","memory","runtime","types"]) {
    for (const [key,expr,value,...rest] of await rows("calls/"+sheet+".out")) {
        if (rest.length || !value) throw Error("bad call "+key);
        if (!samples.has(key!)) { samples.set(key!,[]); files.set(key!,sheet); }
        if (files.get(key!)===sheet) samples.get(key!)!.push(expr+" → "+value);
    }
}
function intrinsic(name:string, row:string[]) {
    const at = row[8]!;
    let meaning = row[9]!.replace(/; (\w)/g,(_,c:string)=>". "+c.toUpperCase());
    let error:string, source:string;
    if (name==="bitcast") {
        meaning="Require equal bit widths and copy the bits into a value of the target primitive type. A Bool target keeps only the low bit.";
        error="bitcast: target type not a leaf primitive type | bitcast: value not a primitive type | bitcast: argument bitsize does not match bitsize of target type";
        source="439–452";
    } else if (/^(sext_int|zext_int|trunc_int|sitofp|uitofp|fptrunc)$/.test(name)) {
        const size:Record<string,string> = {
            sext_int:"SExt: output bitsize must be > input bitsize",
            zext_int:"ZExt: output bitsize must be > input bitsize",
            trunc_int:"Trunc: output bitsize must be < input bitsize",
            fptrunc:"fptrunc: output bitsize must be < input bitsize | Unsupported primitive narrowing pair raises ErrorException: fptrunc: runtime floating point intrinsics require both arguments to be Float16, BFloat16, Float32, or Float64"
        };
        if (name==="fptrunc") meaning="Round Float64 to Float32, Float16 or BFloat16, or Float32 to Float16 or BFloat16, to nearest even. Check that the output is smaller before checking the type pair.";
        if (name==="uitofp") meaning="Read the integer bits as unsigned and round to the nearest target float, breaking ties to even.";
        error="TypeError for non-DataType target. "+name+": target type not a leaf primitive type | "+name+": value is not a primitive type | "+
            (size[name] ?? "IntToFP: runtime floating point intrinsics are not implemented for bit sizes other than 16, 32 and 64");
        source="1060–1079,1715–1736, APInt.c:756–854";
    } else if (/^(shl|lshr|ashr)_int$/.test(name)) {
        const shift = name==="shl_int" ? "left" : "right";
        const fill = name==="ashr_int" ? "the sign bit" : "zero";
        meaning="Shift "+shift+" by the unsigned count in b, filling with "+fill+". A count at least the width leaves only fill bits.";
        error=name+": a is not a primitive type | "+name+": b is not a primitive type";
        source="1239–1276,1657–1662";
    } else if (/^(neg_float|not_int|neg_int|ctlz_int|cttz_int)$/.test(name)) {
        error=(name==="neg_float" ? "neg_float_withtype" : name)+": value is not a primitive type";
        source="1014–1026,1101–1123";
    } else {
        error=name+": types of a and b must match | "+name+": a is not a primitive type";
        source="1215–1235";
        if (name==="udiv_int") meaning="Divide unsigned bit patterns, rounding down and retaining the operand type. Zero divisor is undefined.";
        if (name==="flipsign_int") meaning="Negate the first operand modulo its width if the high bit of the second is set, otherwise keep it.";
        if (name==="add_float" || name==="sub_float") {
            meaning="Round the IEEE "+(name==="add_float" ? "sum" : "difference")+" to nearest even in the input format. NaN payloads depend on the machine.";
            error=name+": types of a and b must match | "+name+": values are not primitive types | "+name+": runtime floating point intrinsics require both arguments to be Float16, BFloat16, Float32, or Float64";
            source="1300–1360";
        }
    }
    return [meaning,error,at+","+source];
}
const related:Record<string,string> = {
    declare_const:"Main only, EvalIr:567–574",
    define_method:"IR, EvalIr:529–537",
    jl_method_def:"IR, EvalIr:529–537",
    apply_type:"EvalIr:398–419, Reflect:603–627",
    _typevar:"Core.TypeVar subset, Params:71–72",
    _abstracttype:"declare_type, EvalIr:576–611",
    _structtype:"declare_struct, EvalIr:576–611",
    _setsuper:"part of declaration, EvalIr:576–611",
    _typebody:"fill_struct, EvalIr:675–706",
    jl_resolve_typegroup:"reserve/fill, EvalIr:613–619,675–706",
    isdefined:"slot only, EvalIr:748",
};
const lines = [["name","kind","first_load","signature","meaning","errors_or_edge","rc1_source","definition","main","no_compiler_plan","calls","rc1_answers"]];
for (const name of [...selected.keys()].sort()) {
    const r = selected.get(name)!;
    const row = def.get(name);
    const kind = r[2]!;
    const note = notes.get(name) ?? (kind==="intrinsic" && row ? intrinsic(name,row) : null);
    const [sig,action] = foreign.get(name) ?? [row?.[2],"-"];
    const examples = samples.get(name);
    if (!note || !sig || !examples || examples.length<3 || (kind==="foreign" && action==="-"))
        throw Error("missing coverage "+name);
    const main = r[13]!=="-" ? "builtins.tsv:"+r[13] : related[name] ?? "-";
    lines.push([name,kind,r[11]!,sig,...note,r[12]!,main,action!,files.get(name)!+".out",examples.join(" | ")]);
}
for (const k of foreign.keys()) if (!selected.has(k)) throw Error("unused foreign plan "+k);
await Bun.write(join(root,"load.tsv"),lines.map(r=>r.join("\t")+"\n").join(""));
console.log(lines.length-1,"load rows,",foreign.size,"foreign plans");
