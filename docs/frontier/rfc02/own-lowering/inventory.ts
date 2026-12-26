// Same byte slices and acceptance rule as docs/design/base-inventory.md.
import { readFileSync } from "node:fs";
import { join } from "node:path";

export const work = process.env.EVAL_WORK!;
export const julia = [process.env.JULIA ?? `${process.env.HOME}/.local/opt/julia-1.14.0-rc1/bin/julia`,
    "-O1", "--startup-file=no", "--threads=1", "-C", "x86-64"];
export const root = process.env.JULIA_SRC!;
if (!root || !work) throw Error("set JULIA_SRC to the source of Julia 1.14.0-rc1 and EVAL_WORK to a scratch directory");
export const kernel = "bazel-bin/crates/verne/kernel/kernel_unproved";
export const image = process.env.IMAGE ?? join(work, "../base.img");
const driver = "bazel-bin/crates/verne/lower/driver/lower_driver_unproved";

export function run(cmd: string[], input = "") {
    const p = Bun.spawnSync(cmd, { stdin: Buffer.from(input), stdout: "pipe", stderr: "inherit" });
    if (!p.success) throw new Error(`${cmd[0]} failed with ${p.exitCode}`);
    return p.stdout.toString().trimEnd().split("\n");
}
export type Row = {
    file: string, mod: string, id: number, line: number, start: number, size: number,
    ir: string, reason: string, methods: string[], source: string, features: string[]
};
export function inventory() {
    const spec = readFileSync("docs/design/base-inventory.md", "utf8");
    const script = spec.split("\x60\x60\x60julia\n")[1].split("\x60\x60\x60")[0];
    const rows: Row[] = [];
    const files = new Map<string, Buffer>();
    for (const record of run([...julia, "-e", script, join(root, "base")])) {
        const [file, mod, id, line, start, size, tags] = record.split("\t");
        if (!files.has(file)) files.set(file, readFileSync(join(root, file)));
        const source = files.get(file)!.subarray(+start, +start + +size).toString();
        const features = (tags ?? "").split(" ");
        rows.push({file, mod, id: +id, line: +line, start: +start, size: +size,
            ir: "", reason: features.includes("head:module") ? "module" : "", methods: [], source, features});
    }
    const todo = rows.filter(r => !r.reason);
    for (let i = 0; i < todo.length; i += 200) {
        const part = todo.slice(i, i + 200);
        const out = run([driver], part.map(r => "ir " + Buffer.from(r.source).toString("hex") + "\n").join(""));
        if (out.length !== part.length) throw new Error("lost a driver response");
        part.forEach((r, j) => {
            const s = out[j];
            if (s === "error" || s === "none") { r.reason = s; return; }
            if (!/^([a-f0-9]{2})+$/i.test(s)) throw new Error(s);
            const ir = Buffer.from(s, "hex").toString();
            if (!ir.startsWith("top\n") || /^(error|ill)$/m.test(ir)) r.reason = "lowering-error";
            else if (/^unreachable$/m.test(ir)) r.reason = "unreachable";
            else if (r.features.some(t => /^call:(ccall|cglobal|llvmcall)$/.test(t))) r.reason = "foreign";
            else {
                r.ir = s;
                r.methods = Array.from(ir.matchAll(/^define_method (.*) body #\d+$/gm), m => m[1]);
            }
        });
    }
    return rows;
}
if (import.meta.main) {
    const rows = inventory();
    console.log(rows.length, rows.filter(r=>!r.reason).length, rows.filter(r=>r.methods.length).length);
    await Bun.write(join(work, "rows.json"), JSON.stringify(rows));
    await Bun.write(join(work, "defs"), rows.filter(r=>r.methods.length).map(r =>
        [r.file,r.line,r.mod,r.methods.join(";"),r.source.split("\n")[0]].join("\t")).join("\n")+"\n");
}
