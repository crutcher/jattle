import { readFileSync, readdirSync } from "node:fs";
import { fail } from "./terms";

// Only roots and cuts belong here. Move counts, branches and concrete
// layouts come from the image and the definition.
export type Job = {
  module: string; image?: string; source?: string; line?: number;
  compact?: boolean; calls?: string[]; cuts?: number[]; errors?: boolean;
  proof?: "grow" | "pop" | "builder" | "collect" | "resize" | "push" | "append" | "filter"; compile?: boolean; loopLine?: number; types?: string[]; invariant?: string;
};
const base = { image: "BaseImage", source: "intfuncs.jl", compact: true };
const extra = { image: "ExtrasImage", source: "extras.jl" };
export const jobs: Record<string, Job> = {
  gcds: { module: "Gcds", compile: true },
  s: { module: "S", compile: true },
  power: { module: "Power", compile: true },
  pairs: { module: "Pairs", compile: true },
  f: { module: "F", compile: true },
  g: { module: "G", compile: true },
  twice: { module: "Twice", calls: ["s"] },
  sref: { module: "Sref" },
  sfield: { module: "Sfield" },
  "add!": { module: "Add" },
  total: { module: "Total" },
  "fill_with!": { module: "FillWith" },
  "add_to!": { module: "AddTo" },
  at_index: { module: "AtIndex" },
  "_fill!": { module: "LibraryFill", source: "array.jl" },
  _gcd: { ...base, module: "BaseInner", line: 80 },
  gcd: { ...base, module: "BaseOuter", line: 53, calls: ["_gcd"], errors: true },
  lcm: { ...base, module: "BaseLcmPaths", line: 136, calls: ["gcd"], cuts: [16] },
  isqrt: { ...base, module: "BaseSqrtPaths", line: 1295, cuts: [11] },
  two_boxes: { ...extra, module: "TwoBoxes" },
  two_fields: { ...extra, module: "TwoFields" },
  per_round: { ...extra, module: "PerRound" },
  "put_second!": { ...extra, module: "PutSecond" },
  "swap_first!": { ...extra, module: "SwapFirst" },
  raise_word: { ...extra, module: "RaiseWord" },
};

// One Julia file can carry a new selection, its probes and a plain
// invariant in AnTT. The same file is used for export and regeneration.
export const roots: Record<string, string> = {
  ProgramsImage: "programs.jl", BaseImage: "base/gcd.jl", ExtrasImage: "extras.jl",
};
for (const file of readdirSync(import.meta.dir + "/base").sort()) {
  if (!/^[a-z][a-z0-9]*(?:_[a-z0-9]+)*\.jl$/.test(file)) continue;
  const text = readFileSync(import.meta.dir + "/base/" + file, "utf8");
  const image = file.slice(0, -3).split("_").map(s => s[0]!.toUpperCase() + s.slice(1)).join("") + "Image";
  for (const block of text.matchAll(/^#= flatten\n([^\n]+)\n([\s\S]*?)^=#$/gm)) {
    const job: Job & { function: string } = JSON.parse(block[1]!);
    const name = job.function;
    // The shared call rules are about these particular exported images.
    if (job.proof && image !== (job.proof === "collect" ? "RangeImage" : "PushImage"))
      fail("put this proof selection in " + (job.proof === "collect" ? "base/range.jl" : "base/push.jl"));
    const path = "base/" + file;
    if (!name || !/^[A-Z]\w*$/.test(job.module) || !Array.isArray(job.types) || Object.hasOwn(jobs, name)
      || ["Lib", "Fuel", "Return"].includes(job.module)
      || image === job.module || (Object.hasOwn(roots, image) && roots[image] !== path) || Object.hasOwn(roots, job.module)
      || Object.values(jobs).some(j => j.module === job.module || j.module === image))
      fail("invalid or duplicate selection in " + path);
    roots[image] = path;
    jobs[name] = { ...job, source: job.source ?? file, image, invariant: block[2]!.trim() };
  }
}
