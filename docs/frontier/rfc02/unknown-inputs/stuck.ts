// bun stuck.ts FILE NAME [CHARS]    where a term's computing halts: the beginning of its normal form, without the `elim`s around the halt
const [file, name, size] = process.argv.slice(2);
const p = Bun.spawnSync(["nice", "-n", "19", process.env.HOME + "/.local/share/rattle-toolchains/3237c149/antt", "nf", file!, name!], { cwd: import.meta.dir });
const err = p.stderr.toString().split("\n").filter(l => !/note:|warning/.test(l)).join("\n");
let t = p.stdout.toString().replace(/std\.(List|Option|Bool)\.|julia\.(\w+)\.|Prim\.Native\.Nat\./g, "").replace(/^(λ [^.]*\. )/, "");
let cut = 0;
for (;;) { const m = /^(…\[not reached\] |elim (\w+ \{[\d, ]*\} \(λ[^)]*\) )?|\()+/.exec(t); if (!m || !m[0]) break; t = t.slice(m[0].length); cut++; }
console.log(t.slice(0, Number(size ?? 300)) + (err.trim() ? "\n" + err.slice(0, 800) : ""));
