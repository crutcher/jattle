// Only the kernel may attest method identity. The driver checks source identity,
// the framing of both outputs and the completeness of the run.
import { existsSync, readFileSync } from "node:fs";
import { path, type Test } from "./run";
import { work, type Row } from "./inventory";

type Pair = {
    old: string, fresh: string, input: string, outcome: string, how: string,
    cause: string, printed: boolean, a: string, b: string
};
type Result = { reason: string, pairs: Pair[] };
const skipped = (reason: string): Result => ({reason,pairs:[]});

export function compare(t: Test, row: Row): Result {
    if (!t.selected) return skipped(t.args.length ? "outside probe set" : "no input");
    if (!existsSync(path(t)+".json")) return skipped("stopped before comparison");
    const {exit,out,err} = JSON.parse(readFileSync(path(t)+".json","utf8"));
    if (exit !== 0) {
        if (err.includes("the step limit")) return skipped("step limit");
        if (err.includes("not supported: our front end:")) return skipped("front end stopped");
        if (exit === 70) return skipped("kernel stopped");
        return skipped("setup or process failed");
    }
    const lines: string[] = err.trimEnd().split("\n");
    const records = lines.filter(s => s.startsWith("pair\t"));
    // Branches can contain definitions for other architectures (combinatorics.jl:36).
    const installs = lines.filter(s=>s.startsWith("installed\t"));
    const n = Number(installs[0]?.split("\t")[1]);
    if (installs.length !== 1 || !(n > 0 && n <= row.methods.length)) return skipped("installation count");
    if (!records.length) return skipped("no replacement witnessed");
    const pairs: Pair[] = [];
    const output = Buffer.from(out,"hex").toString("latin1");
    const pieces = output.split("--begin-call--\n");
    if (pieces.shift() !== "" || pieces.length !== records.length*2 ||
        !pieces.every(p => p.endsWith("--end-call--\n") && p.split("--end-call--\n").length === 2))
        throw new Error("unframed stdout in " + t.key);
    const seen = new Set<string>();
    for (const [j,s] of records.entries()) {
        const [,i,old,fresh,file,line,name,threw,raised,same,x,y,how] = s.split("\t");
        if (!t.args[+i-1] || seen.has(i) || !+old || !+fresh || old === fresh || !how ||
            (same === "true") !== (how !== "different")) throw new Error("invalid witness " + s);
        seen.add(i);
        if (file !== t.file || +line !== t.line || name !== t.name) return skipped("source mismatch");
        if (j && (pairs[0].old !== old || pairs[0].fresh !== fresh)) return skipped("multiple dispatch targets");
        const a = JSON.parse(x), b = JSON.parse(y);
        let cause = "";
        if (same !== "true") {
            if (raised === "true" && b === "a MethodError: a #kwcall" &&
                err.includes("a keyword call without its names")) cause = "keywords #2046";
            else if (raised === "true" && b === "a UndefVarError: :literal_pow") cause = "negative literal power";
            else if (raised === "true" && b.startsWith("a UndefVarError: :.")) cause = "broadcast #2093";
            else if (file === "abstractarray.jl" && name === "zero" && t.args[+i-1].includes("CartesianIndices(") &&
                     b === "a Array{CartesianIndex{1}, 1}" && ["a TypeError","a Array{Union{}, 1}"].includes(a)) cause = "kernel inference";
            else cause = "investigate";
        }
        if (pieces[2*j] !== pieces[2*j+1]) cause = "stdout";
        const outcome = threw === raised ? (threw === "true" ? "throw" : "value") :
            threw === "true" ? "throw to value" : "value to throw";
        pairs.push({old,fresh,input:t.args[+i-1],outcome,how,cause,printed:pieces[2*j] !== "--end-call--\n",a,b});
    }
    return {pairs, reason: pairs.length === t.args.length ? "" : "some calls missed"};
}

function counts(xs: string[]) {
    const n = new Map<string,number>();
    for (const x of xs) n.set(x,(n.get(x)??0)+1);
    return Object.fromEntries(n);
}
const distinct = (xs: string[]) => [...new Set(xs)].sort().join(",") || "-";
const failed = (p: Pair) => !!p.cause;
export async function table(rows: Row[], all: Test[], ir: (string|number)[][], dest: string, excluded = new Map<Test,string>()) {
    const results = all.map(t => ({...t,...(excluded.has(t) ? skipped(excluded.get(t)!) : compare(t,rows[t.row]))}));
    const byRow = new Map<number,typeof results>();
    const methods = results.filter(t=>t.pairs.length);
    if (new Set(methods.map(t=>t.pairs[0].old)).size !== methods.length)
        throw new Error("counted an image method twice");
    for (const t of results) {
        if (!byRow.has(t.row)) byRow.set(t.row,[]);
        byRow.get(t.row)!.push(t);
    }
    const body = rows.map((r,i) => {
        const tests = byRow.get(i) ?? [];
        const ran = tests.filter(t => t.pairs.length);
        const pairs = ran.flatMap(t => t.pairs);
        const bad = pairs.filter(failed);
        const status = r.reason ? "refused" : bad.length ? "different" : pairs.length ? "same" : "not called";
        const reason = r.reason || (bad.length ? distinct(bad.map(p=>p.cause)) :
            ran.length ? "-" : !r.methods.length ? "no method" :
            !r.features.includes("def") ? "implicit method" :
            !all.length ? "world control" : !tests.length ? "no site match" : distinct(tests.map(t=>t.reason)));
        const names = distinct(r.methods.map(m=>m.split("(")[0] || "(call)"));
        const ids = ran.map(t=>[t.mod,t.pairs[0].old,t.pairs[0].fresh,t.pairs.length,t.pairs.filter(failed).length].join("/")).sort().join(",") || "-";
        return [r.file.slice(5),r.id,r.line,r.start,r.size,r.methods.length,names,status,reason,
            ran.length,pairs.length,pairs.filter(p=>p.outcome==="throw").length,bad.length,ids,...ir[i]];
    });
    const header = "file stmt line byte size definitions name status detail methods calls both_threw differences module/old/new/calls/differences bodies shape aligned longer";
    await Bun.write(dest, [header.split(" "),...body].map(r=>r.join("\t")+"\n").join(""));
    const pairs = methods.flatMap(t=>t.pairs);
    const bad = pairs.filter(failed);
    const problems = methods.filter(t=>t.pairs.some(failed));
    const enough = methods.filter(t=>t.pairs.length>=3);
    const allThrow = (t: typeof methods[number]) => t.pairs.every(p=>p.outcome==="throw");
    console.log({
        statements:counts(body.map(r=>String(r[7]))),
        detail:counts(body.map(r=>String(r[8]))),
        instructions:rows.reduce((n,r)=>n+r.methods.length,0),
        withMethod:rows.filter(r=>r.methods.length).length,
        direct:rows.filter(r=>r.methods.length && r.features.includes("def")).length,
        selected:all.filter(t=>t.selected).length,
        missed:counts(results.filter(t=>t.selected && t.reason).map(t=>t.reason)),
        methods:methods.length, atLeastThree:enough.length, allThrow:methods.filter(allThrow).length,
        threeReturning:methods.filter(t=>t.pairs.filter(p=>p.outcome==="value").length>=3).length,
        base:methods.filter(t=>t.mod==="Base").length, core:methods.filter(t=>t.mod==="Core").length,
        baseThree:enough.filter(t=>t.mod==="Base").length, disagree:problems.length,
        methodCauses:counts(problems.map(t=>distinct(t.pairs.filter(failed).map(p=>p.cause)))),
        calls:pairs.length, wrong:bad.length, causes:counts(bad.map(p=>p.cause)),
        printed:pairs.filter(p=>p.printed).length, how:counts(pairs.map(p=>p.how)),
        inputs:counts(pairs.map(p=>p.input.split(/[|/]/)[0])), outcomes:counts(pairs.map(p=>p.outcome)),
        wrongOutcomes:counts(bad.map(p=>p.outcome))
    });
    if (all.length) await Bun.write(work+"/results.json",JSON.stringify(results));
    for (const t of problems) {
        const p = t.pairs.find(failed)!;
        console.log(t.file,t.line,t.name,t.pairs.filter(failed).length,p.cause,p.input,p.a,p.b);
    }
    if (bad.some(p=>p.cause==="investigate" || p.cause==="stdout")) throw new Error("review differences");
}
