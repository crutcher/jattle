import { resolve } from "node:path";
import { mkdirSync, readFileSync, existsSync } from "node:fs";
import { createHash } from "node:crypto";
import { kernel, image, work, type Row } from "./inventory";

const suite = /^(boot|int|intfuncs|float|number|floatfuncs|char|bool|rational|complex|math|operators|tuple|missing|pair|hashing|promotion|twiceprecision|div|multinverses|fastmath)\.jl$/;
const otherFiles = new Set(`
Base Base_compiler abstractarray abstractarraymath abstractdict abstractset accumulate anyall array
arraymath bitarray bitset cartesian combinatorics coreio error essentials expr generator indices
multidimensional namedtuple ordering osinfo pair parse path permuteddimsarray promotion range
reduce reducedim reflection reinterpretarray reshapedarray runtime_internals set simdloop
slicearray some sort subarray syntax traits version views Enums uuid
`.trim().split(/\s+/));

// Stay with value operations. In particular, never run arbitrary file or process
// operations merely because their argument types accept a String or an Int.
function select(file: string, name: string) {
    if (file === "coreio.jl") return /^(print|println|write)$/.test(name);
    if (file === "show.jl" || file === "errorshow.jl")
        return /^(show|print|summary|showerror|show_index|dims2string|inds2string|isgensym|is_quoted|demangle_function_name|operator_precedence|operator_associativity)$/.test(name);
    if (file === "gmp.jl" || file === "mpfr.jl") return /^(big|BigInt|widen)$/.test(name);
    if (file.startsWith("parsers/") || file.startsWith("ryu/")) return !/^(pow2|pow5|indexforexp|lengthforindex)$/.test(name);
    if (file.startsWith("toml/")) return /^(is|ok_end_value|stop_candidates)/.test(name);
    if (suite.test(file)) return !/^(_set|atdoc!|append_c_digits_fast|_in_tuple|_find(first|last)_rec)/.test(name);
    if (file.startsWith("special/")) return !/^(paynehanek|rem_pio2_kernel)$/.test(name);
    if (file.startsWith("strings/"))
        return !/^(ansi_write_?|_nthbyte|_length|_thisind_str|pointer|_free_pat_replacer|_r?searchindex)$/.test(name);
    if (!otherFiles.has(file.replace(/\.jl$/,""))) return false;
    return !name.endsWith("!") && !/^(eval|include|_unsafe|_methods|method_instances|methods|_set|_grow|gen_bitarrayN|_parse|_prechecked|_mem|fieldoffset|_fieldindex|_lookup|check_valid_region|_getindex|skipspace|_reverse|_sort|_mapreduce|_firstslice|_firstreducedslice|_find|_insertdims|_delete|_copy|_reshape|_shrink|_iterat|_compute_linear_layout)/.test(name);
}

const digest = (data: string | Buffer) => createHash("sha256").update(data).digest("hex");
const quote = (s: string) => JSON.stringify(s).replaceAll("$","\\$");
export type Test = {
    row: number, file: string, line: number, mod: string, name: string, sig: string, args: string[],
    code: string, selected: boolean, key: string
};
export function tests(rows: Row[], lines: string[]) {
    const version = "240M-" + digest(readFileSync(kernel)) + digest(readFileSync(image));
    const all: Test[] = [];
    for (const raw of new Set(lines)) {
        const [idx,file,line,mod,name,sig,...inputs] = raw.split("\t");
        const r = rows[+idx];
        if (r.file !== "base/" + file) throw new Error("stale index");
        const f = `getfield(${mod}, Symbol(${quote(name)}))`;
        let args = inputs.slice();
        // A private helper often takes Any but expects a predicate, a tuple of
        // repetition counts or a dispatch signature. Supply the actual shapes.
        // A nonempty scratch vector has uninitialized entries.
        if (name === "make_scratch" && sig.includes(", Nothing,"))
            args = ["UInt8","String","Char"].map(t=>`edge|nothing,${t},0`);
        if (name === "raise_match_failure")
            args = ["abs","sign","isodd"].map(f=>`edge|:${f},Tuple{typeof(${f}),Int}`);
        if (name === "repeat_inner_outer") {
            const inner = sig.includes(", Nothing, ") ? "nothing" : "(2,)";
            const outer = sig.endsWith(", Nothing}") ? "nothing" : "(2,)";
            args = ["1:2","2:4","4:4"].map(r=>`edge|${r},${inner},${outer}`);
        }
        if (name === "_simple_count" && sig.endsWith(", Any, Any, Any}"))
            args.push("edge|isodd,1:3,0","edge|iseven,1:4,1");
        if (name === "_count" && file === "reducedim.jl" && sig.endsWith(", Any, Any}"))
            args.push("edge|isodd,1:3,1,0","edge|iseven,1:4,1,1");
        if (name === "unescape_string" && sig.endsWith(", AbstractString, Any}"))
            args = ['edge|"abc",()', 'edge|"aβ",()', 'edge|"",()'];
        if (name === "startswith" && sig.includes(", IO,")) args.length = 0;
        if (name === "unsafe_trunc" && sig.includes("UInt")) {
            for (let i = args.length-1; i >= 0; i--) if (args[i].includes("-")) args.splice(i,1);
        }
        if (name === "escaped_char_width") args.push("edge|'\\n'");
        if (name === "escape_raw_string" && sig.endsWith(", AbstractString}") && !sig.includes(", IO,")) args.push('edge|"a\\"b"');
        const calls = args.map(a => `(${f},${a.slice(a.indexOf("|")+1)})`);
        const code = `ccall(:verne_include, Any, (Any, Any, Any), ${mod}, ${quote(r.source)},\n    (${quote(file)}, ${calls.join(", ")}))\n`;
        const selected = args.length > 0 && select(file,name) && r.features.includes("def") &&
            r.methods.every(m => m.startsWith(name+"(")) &&
            !r.features.includes("head:struct") && !r.features.includes("head:abstract");
        all.push({row:+idx,file,line:+line,mod,name,sig,args,code,selected,key:digest(version+code).slice(0,24)});
    }
    return all;
}

export const path = (t: Test) => work + "/runs/" + t.key;
export async function execute(all: Test[]) {
    mkdirSync(work + "/runs", { recursive: true });
    const queue = all.filter(t => t.selected && !existsSync(path(t)+".json"));
    const priority = (t: Test) => ["//","H_SMALL_X","ATAN_SMALL_X","ACOS_X_MIN_THRESHOLD","first","last","limitrepr","escape_raw_string","unescape_string","escaped_char_width","negate","normpath","encode_uri_component"].includes(t.name) ? 0 : 1;
    queue.sort((a,b) => priority(a)-priority(b));
    console.log(queue.length, "to run");
    let next = 0;
    async function worker() {
        while (next < queue.length) {
            const t = queue[next++];
            const dest = path(t);
            await Bun.write(dest+".jl", t.code);
            const p = Bun.spawn([resolve(kernel),resolve(image),"run",dest+".jl","--limit","240000000"],
                {stdin:"ignore",stdout:"pipe",stderr:"pipe",cwd:work});
            const timeout = setTimeout(() => p.kill(), 90000);
            const [exit,out,err] = await Promise.all([p.exited,new Response(p.stdout).bytes(),new Response(p.stderr).text()]);
            clearTimeout(timeout);
            await Bun.write(dest+".json",JSON.stringify({exit,out:Buffer.from(out).toString("hex"),err}));
            if (next % 100 === 0) console.log(next, "of", queue.length);
        }
    }
    await Promise.all([worker(),worker(),worker()]);
}
