// One run of the evaluator on one pack, in a process of its own. For its memory, put "/usr/bin/time", "-f", "%M" before it.
export function evaluate(bin: string, args: string[], limit: number, before: string[] = []) {
  const p = Bun.spawnSync([...before, bin, ...args], { stdout: "pipe", stderr: "pipe", timeout: limit * 1000, killSignal: "SIGKILL", maxBuffer: 200_000_000 });
  if (p.exitedDueToTimeout) throw Error("no answer in " + limit + " s");
  if (!p.success) throw Error("the evaluator ended with " + (p.signalCode ?? p.exitCode) + ": " + p.stderr.toString().trim().slice(-300));
  const wire = p.stdout.toString(), end = wire.trimEnd().split("\n").at(-1)!;
  const [load, elapsed, collections, copied, saved = 0] = end.split(" ").slice(1).map(Number);
  if (!load || !elapsed) throw Error("the evaluator gave no timing");
  // `T` ends an answer, and `P` a part of a plain run that was stored to go on with
  return { wire, over: end.startsWith("T "), peak_kib: Number(p.stderr.toString().trim()) || 0, load_ns: load, ns: elapsed + saved, saved_ns: saved, collections: collections!, copied: copied! };
}
