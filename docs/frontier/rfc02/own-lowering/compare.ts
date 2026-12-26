// Compare unoptimized method bodies from rc1 with the inventory's emitted IR.
import { compareCode, parseAnswer, splitArgs, statement, type Code, type V } from "../../../../tools/typescript/src/ir_parity";
import { julia, run, work, type Row } from "./inventory";
import { writeSites } from "./plan";

type Match = { line: number, mod: string, name: string, arity: number, julia: Code,
    verne: Code, exact: boolean, aligned: number, size: number, straight: boolean };
const key = (row: number, name: string, arity: number) => JSON.stringify([row,name,arity]);

// In straight-line code, remove the standalone reads of slots that
// Verne puts before a call. Leave globals and literals in place. Compare
// slot numbers literally. Refuse unparsed forms with embedded SSA references.
function inlineSlots(c: Code) {
    const refs: V[] = ["invalid"];
    const code: V[] = [];
    let valid = true;
    function map(v: V): V {
        if (typeof v === "string" && /%\d+/.test(v)) valid = false;
        if (!Array.isArray(v)) return v;
        if (v[0] === "ssa") {
            const r = refs[Number(v[1])];
            if (!r) valid = false;
            return r ?? "invalid";
        }
        return v.map(map);
    }
    for (const raw of c[2]) {
        const s = statement(raw);
        if (!Array.isArray(s) || !["atom","call","return"].includes(String(s[0]))) return null;
        if (s[0] === "atom" && Array.isArray(s[1]) && s[1][0] === "slot") refs.push(s[1]);
        else {
            code.push(map(s));
            refs.push(["ssa",code.length]);
        }
    }
    return valid ? JSON.stringify(code) : null;
}

export async function compare(rows: Row[]) {
    await writeSites(rows);
    const lines = run([...julia,import.meta.dir+"/bodies.jl",work+"/sites"]);
    const byKey = new Map<string,string[][]>();
    for (const line of lines) {
        const record = line.split("\t");
        const [id,,,,name,arity] = record;
        const k = key(+id,name,+arity);
        if (!byKey.has(k)) byKey.set(k,[]);
        byKey.get(k)!.push(record);
    }
    const scores: Match[][] = rows.map((r,id) => {
        if (!r.methods.length || !r.features.includes("def")) return [];
        const parsed = parseAnswer(r.ir);
        if (!parsed || parsed[1]) return [];
        const [top,...rest] = parsed[0];
        if (!top || top[0] !== "top" || rest.some(c=>c[0] !== "body")) return [];
        const defs = top[2].flatMap(s=>{
            const m = /^define_method ([^(]+)\((.*)\) body #(\d+)$/.exec(s);
            return m ? [{k:key(id,m[1],m[2] ? splitArgs(m[2]).length : 0), index:+m[3]}] : [];
        });
        const out: Match[] = [];
        for (const {k,index} of defs) {
            const candidates = byKey.get(k);
            if (candidates?.length !== 1 || defs.filter(d=>d.k===k).length !== 1) continue;
            const [,,line,mod,name,arity,hex] = candidates[0];
            const ans = parseAnswer(hex);
            if (!ans || ans[1] || ans[0].length !== 1 || !rest[index]) continue;
            const j = ans[0][0], v = rest[index];
            const exact = JSON.stringify(j) === JSON.stringify(v);
            const aligned = compareCode([j[1],j[2].map(statement)], [v[1],v[2].map(statement)]).length;
            const size = Math.max(j[2].length,v[2].length);
            const direct = inlineSlots(j);
            const straight = direct !== null && direct === inlineSlots(v);
            out.push({line:+line,mod,name,arity:+arity,julia:j,verne:v,exact,aligned,size,straight});
        }
        return out;
    });
    await Bun.write(work+"/bodies.json",JSON.stringify(scores));
    const ms = scores.flat();
    console.log("Body matches",ms.length,"in",scores.filter(x=>x.length).length,"statements",{
        exact:ms.filter(x=>x.exact).length,
        fullAlignment:ms.filter(x=>x.aligned===x.size).length,
        extraStraight:ms.filter(x=>x.straight && x.aligned!==x.size).length,
        paired:ms.reduce((n,x)=>n+x.aligned,0),total:ms.reduce((n,x)=>n+x.size,0)
    });
    return scores.map(a=> {
        const categories = a.map(m=>m.exact?"exact":m.size === m.aligned?"aligned":m.straight?"slot reads":"other");
        const summary = categories.sort().join(",") || "-";
        return [a.length,summary,a.reduce((n,x)=>n+x.aligned,0),a.reduce((n,x)=>n+x.size,0)];
    });
}
if (import.meta.main) await compare(await Bun.file(work+"/rows.json").json());
