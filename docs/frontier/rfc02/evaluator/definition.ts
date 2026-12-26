// Which definition it is: each count copies the one that it's given, and says which one that was.
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";

/** The checksum that the yardstick's log gives: sha256 of all .antt files, one after another by name. */
export function checksum(folder: string) {
  const sum = new Bun.CryptoHasher("sha256");
  for (const f of readdirSync(folder).filter(f => f.endsWith(".antt")).sort()) sum.update(readFileSync(folder + "/" + f));
  return sum.digest("hex").slice(0, 12);
}

/** Copies its modules, without the examples, as compare.py and yardstick.py do. */
export function copy(from: string, to: string) {
  const lib = readFileSync(from + "/Lib.antt", "utf8").split("\n").filter(l => !/Image$|mod Examples$|mod Table$/.test(l));
  mkdirSync(to, { recursive: true });
  writeFileSync(to + "/Lib.antt", lib.join("\n"));
  for (const l of lib) {
    const name = l.match(/^(?:pub )?mod (\w+)/)?.[1];
    if (name && existsSync(from + "/" + name + ".antt")) copyFileSync(from + "/" + name + ".antt", to + "/" + name + ".antt");
  }
  return checksum(to);
}

/** The commit that a folder is at, or nothing if it's in no checkout. */
export function commit(folder: string) {
  const git = (...args: string[]) => { const p = Bun.spawnSync(["git", "-C", folder, ...args], { stderr: "ignore" }); return p.success ? p.stdout.toString().trim() : ""; };
  const at = git("log", "-1", "--format=%h", "--", ".");
  return at && "commit " + at + (git("status", "--porcelain", "--", ".") ? " and changes that aren't committed" : "");
}
