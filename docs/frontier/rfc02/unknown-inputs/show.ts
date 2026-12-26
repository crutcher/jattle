// antt nf's lists of numbers, with the names readable: bun show.ts FILE NAME
const [file, name] = process.argv.slice(2);
const p = Bun.spawnSync(["nice","-n","19",process.env.HOME + "/.local/share/rattle-toolchains/3237c149/antt","nf",file!,name!], {cwd: import.meta.dir});
let t = p.stdout.toString() + p.stderr.toString();
t = t.replace(/(?:\b\d+ ∷ )+(?:std\.List\.)?\[\]/g, m => "'" + m.match(/\d+/g)!.map(n => String.fromCodePoint(+n)).join("") + "'");
console.log(t);
