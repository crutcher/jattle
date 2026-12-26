import { run, work, root, julia, type Row } from "./inventory";

export async function writeSites(rows: Row[]) {
    const list = rows.flatMap((r,i) => {
        const names = new Set(r.methods.map(m => m.split("(")[0]).filter(Boolean));
        const end = r.line + r.source.split("\n").length - 1;
        return Array.from(names, n => [i,r.file.slice(5),r.line,end,n].join("\t"));
    });
    await Bun.write(work + "/sites",list.join("\n")+"\n");
}
export async function plan(rows: Row[]) {
    await writeSites(rows);
    return run([...julia,import.meta.dir+"/plan.jl",work+"/sites",root+"/base"]);
}
if (import.meta.main) {
    const probes = await plan(await Bun.file(work + "/rows.json").json());
    await Bun.write(work + "/plan",probes.join("\n")+"\n");
}
