// Where the tools are: AnTT and its library as definition/check.sh finds them, Julia as definition/tools/compare.py does.
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { resolve } from "node:path";

const repo = resolve(import.meta.dir, "../../../..");
const need = (what: string, how: string, paths: string[]) => {
  const found = paths.find(path => existsSync(path));
  if (!found) throw Error("No " + what + " at " + paths.join(" or ") + ". " + how);
  return found;
};

// Rattle's checkout is beside the main checkout of this repository, or where RATTLE says
function rattle() {
  if (process.env.RATTLE) return resolve(process.env.RATTLE);
  const p = Bun.spawnSync(["git", "-C", repo, "rev-parse", "--path-format=absolute", "--git-common-dir"], { stderr: "ignore" });
  if (!p.success) throw Error("This is no git checkout, so say with RATTLE where Rattle's is");
  return resolve(p.stdout.toString().trim(), "../../rattle");
}

export const antt = () => process.env.ANTT ?? need("AnTT", "Build it there, or set ANTT",
  [homedir() + "/.local/share/rattle-toolchains/3237c149/antt", rattle() + "/antt/target/release/antt"]);

export const julia = () => need("Julia 1.14.0-rc1", "Set JULIA",
  [process.env.JULIA ?? homedir() + "/.local/opt/julia-1.14.0-rc1/bin/julia"]);

export const evaluator = () => need("evaluator",
  "Build it, in " + repo + ": bazel build //docs/frontier/rfc02/evaluator:evaluator_unproved. Or set EVAL_BIN",
  [process.env.EVAL_BIN ?? repo + "/bazel-bin/docs/frontier/rfc02/evaluator/evaluator_unproved"]);

/** The text of an antt-project.json: `more` are the libraries that this one uses besides AnTT's own. */
export function project(name: string, more: Record<string, string> = {}) {
  const lib = rattle() + "/antt/lib", logic = rattle() + "/rattle/logic/semantics";
  need("library of AnTT", "Set RATTLE to Rattle's checkout", [lib + "/native"]);
  return JSON.stringify({
    name,
    mounts: { std: lib, native: lib + "/native", text: lib + "/native-text", RattleIeee: logic + "/ieee", RattleIntegers: logic + "/integers", ...more },
    "native-extensions": ["nat", "char", "string"],
  });
}
