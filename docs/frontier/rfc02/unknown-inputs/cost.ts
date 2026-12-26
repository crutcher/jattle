// bun cost.ts FILE      steps, milliseconds and peak memory of each declaration of a file, checked from nothing, from `antt report`
const p = Bun.spawnSync(["nice", "-n", "19", process.env.HOME + "/.local/share/rattle-toolchains/3237c149/antt", "report", "--no-cache", process.argv[2]!], { cwd: import.meta.dir });
const r = JSON.parse(p.stdout.toString()), n = (x: any) => Number(x ?? 0);
const row = (name: string, status: string, c: any, steps: number, peak: number) =>
  console.log(name.padEnd(22) + status.padEnd(10) + (steps + " steps").padStart(16) + ((n(c.elab_micros) + n(c.kernel_micros)) / 1000).toFixed(1).padStart(10) + " ms" + (peak / 1e6).toFixed(1).padStart(8) + " MB");
for (const d of r.declarations)
  row(d.name, d.status, d.counters, n(d.steps.elaboration) + n(d.steps.kernel), Math.max(n(d.memory.elaboration_peak_bytes), n(d.memory.kernel_peak_bytes)));
const c = r.counters;
row("the file", "", c, n(c.elab_steps) + n(c.kernel_steps), Math.max(n(c.elab_peak_bytes), n(c.kernel_peak_bytes)));
