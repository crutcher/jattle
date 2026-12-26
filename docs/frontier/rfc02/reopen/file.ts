// One gzip member. JSON carries the source and AnTT image verbatim.
// The binary graph carries all checkpoints, including the final Talk.
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { antt, evaluator, project } from "../evaluator/find";
import { copy } from "../evaluator/definition";
import { pack } from "../evaluator/pack";
import { compareCuts, Graph } from "./graph";
import { excerpts, type Snippets } from "./source";

export const here = import.meta.dir;
export const read = (file: string) => readFileSync(file, "utf8");
const digest = (s: string | Uint8Array) => new Bun.CryptoHasher("sha256").update(s).digest("hex");

export function scratch() {
  const temp = mkdtempSync(resolve(process.env.EVAL_WORK || tmpdir(), "reopen-"));
  mkdirSync(temp + "/src");
  return temp;
}

export function command(cwd: string, argv: string[], stdin = Buffer.alloc(0), both = false) {
  const p = Bun.spawnSync(argv, { cwd, env: { ...process.env, TMPDIR: cwd, PATIENCE: "25000000" },
    stdin, stdout: "pipe", stderr: "pipe", maxBuffer: 256 * 1024 * 1024 });
  if (!p.success) throw Error(`${argv[0]} failed (${p.signalCode || p.exitCode})\n` +
    (p.stderr.toString() + p.stdout.toString()).slice(0, 1800));
  return both ? Buffer.concat([p.stdout,p.stderr]) : p.stdout;
}

export type Program = {
  name: string; source: string; line: number; image: string; stdin: string; stride: number;
};
type Header = Program & {
  snippets: Snippets; sha256: ReturnType<typeof identify>; moves: number; ending: string; requests: number;
};

function identify(p: Program, definition: string, ctors: string[]) {
  return { source: digest(p.source), image: digest(p.image), definition,
    flight: digest(read(here + "/Flight.antt") + read(here + "/../evaluator/theorem/Claim.antt")),
    constructors: digest(JSON.stringify(ctors)) };
}

function entry(p: Program) {
  const header = p.image.split("\n", 5).find(l => l.startsWith("-- Written by tools/export.jl --batch from input.jl: "));
  if (!header || !/(0 calls and 1 throws|1 calls and 0 throws)\.$/.test(header))
    throw Error("Expected one exported entry");
  const table = header.endsWith("0 calls and 1 throws.") ? "throws" : "calls";
  const input = Buffer.from(p.stdin, "base64");
  return `from Prim.Native.Nat use ℕ
from std.List use List, []${input.length ? ", ◌∷◌" : ""}
from julia.State use Val
from julia.Lists use nth
from film.InputImage use ${table}
from film.Claim use program
abbrev pub call : Val
call = program (nth ${table} 0)
abbrev pub stdin : List ℕ
stdin = ${input.length ? "[ " + input.join(", ") + " ]" : "[]"}
`;
}

export class Run {
  readonly ctors: string[];
  readonly sha256: ReturnType<typeof identify>;
  readonly binary: string;
  constructor(readonly dir: string, readonly program: Program) {
    this.binary = resolve(evaluator());
    const def = dir + "/julia", src = dir + "/src/";
    const version = copy(here + "/../definition/src", def + "/src");
    writeFileSync(def + "/antt-project.json", project("julia"));
    writeFileSync(dir + "/antt-project.json", project("film", { julia: def }));
    copyFileSync(here + "/../evaluator/theorem/Claim.antt", src + "Claim.antt");
    copyFileSync(here + "/Flight.antt", src + "Flight.antt");
    writeFileSync(src + "InputImage.antt", program.image);
    writeFileSync(src + "Entry.antt", entry(program));
    writeFileSync(src + "Lib.antt", "pub mod Claim\npub mod InputImage\npub mod Entry\npub mod Flight\n");
    const core = command(dir, [antt(), "print", "-j", "1", "--process-memory", "3GiB", "--standalone",
      "src/Flight.antt", "machine"]);
    writeFileSync(dir + "/core", core);
    pack(dir + "/core", "film.Flight.machine", dir + "/pack");
    this.ctors = JSON.parse(read(dir + "/pack.json")).ctors;
    this.sha256 = identify(program, version, this.ctors);
  }

  compute(limit: number, stride: number, cut?: number | "boot") {
    const file = cut === undefined ? "cuts" : "page";
    const output = command(this.dir, [this.binary, "pack", "--history", file, String(limit), String(stride),
      ...cut === undefined ? [] : ["cuts", String(cut)]]);
    const [moves, ns, collections] = output.toString().trim().split(" ").map(Number);
    const graph = new Graph(readFileSync(this.dir + "/" + file), this.ctors);
    if (graph.moves !== moves || graph.roots.length !== 1 + Math.ceil(moves! / stride))
      throw Error("Bad checkpoint count");
    return { graph, seconds: ns! / 1e9, collections };
  }

  save(path: string, graph: Graph, ending: string) {
    graph.checkNames();
    const header: Header = { ...this.program, snippets: excerpts(graph), sha256: this.sha256, moves: graph.moves, ending,
      requests: graph.num(graph.get(graph.roots.at(-1)!, "seen")) };
    const json = Buffer.from(JSON.stringify(header) + "\n");
    const data = Buffer.concat([json, readFileSync(this.dir + "/cuts")]);
    const file = Buffer.concat([Buffer.from("Reopen1 " + digest(data) + "\n"), Bun.gzipSync(data, { level: 9 })]);
    writeFileSync(path, file, { flag: "wx", mode: 0o600 });
    return file.length;
  }
}

// Read only trusted recordings. Digests detect corruption and version
// skew. They cannot authenticate a sender. Julia is never run here.
export class Recording {
  readonly dir = scratch();
  readonly run: Run;
  readonly header: Header;
  readonly cuts: Graph;
  private cache = new Map<number, Graph>();
  constructor(path: string) {
    try {
      const file = readFileSync(path);
      if (file.subarray(0, 8).toString() !== "Reopen1 ") throw Error("Expected a Reopen1 file");
      const data = Buffer.from(Bun.gunzipSync(file.subarray(73)));
      if (file.subarray(8, 72).toString() !== digest(data)) throw Error("Recording checksum mismatch");
      const split = data.indexOf(10);
      const h: Header = this.header = JSON.parse(data.subarray(0, split).toString());
      this.run = new Run(this.dir, h);
      if (JSON.stringify(h.sha256) !== JSON.stringify(this.run.sha256))
        throw Error("Source, image, definition, driver or constructor table differs");
      const graph = this.cuts = new Graph(data.subarray(split + 1), this.run.ctors);
      if (h.moves !== graph.moves || graph.roots.length !== 1 + Math.ceil(h.moves / h.stride) ||
          h.requests !== graph.num(graph.get(graph.roots.at(-1)!, "seen"))) throw Error("Bad history header");
      graph.checkNames();
      writeFileSync(this.dir + "/cuts", data.subarray(split + 1));
    } catch (e) { this.close(); throw e; }
  }

  close() { rmSync(this.dir, { recursive: true, force: true }); }

  // This time boot from the image. The only part of the saved run
  // supplied to the step function is its final log and entry count.
  verify() {
    const { graph, seconds } = this.run.compute(this.header.moves, this.header.stride, "boot");
    if (graph.moves !== this.header.moves) throw Error("Replay ended at another move");
    compareCuts(this.cuts, graph, this.cuts.roots.map((_, i) => [i, i]));
    return seconds;
  }

  // Each page includes both endpoints. Keep two so stepping across
  // a boundary and immediately going back costs just one new replay.
  page(index: number) {
    const { stride, moves } = this.header;
    let g = this.cache.get(index);
    if (!g) {
      const count = Math.min(stride, moves - index * stride);
      g = this.run.compute(count, 1, index).graph;
      if (g.moves !== count) throw Error("Page ended early");
      compareCuts(this.cuts, g, [[index, 0], [index + 1, count]]);
      if (this.cache.size === 2) this.cache.delete(this.cache.keys().next().value!);
    }
    this.cache.delete(index);
    this.cache.set(index, g);
    return g;
  }

  at(n: number, needEffects = false): [Graph, number] {
    const { stride, moves } = this.header;
    if (!Number.isSafeInteger(n) || n < 0 || n > moves) throw Error("Choose a move from 0 to " + moves);
    if (!n || !needEffects && (n === moves || n % stride === 0))
      return [this.cuts, this.cuts.roots[Math.ceil(n / stride)]!];
    const i = Math.floor((n - 1) / stride), g = this.page(i);
    return [g, g.roots[n - i * stride]!];
  }
}
