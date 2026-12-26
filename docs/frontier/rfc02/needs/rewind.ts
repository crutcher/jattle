// A reader for an archive created by run.ts. Open only trusted AnTT projects.
import { resolve } from "node:path";
import { init, normal, run, work, write } from "./common";

export function rewind(archive: string, moves: number[]) {
  if (!moves.length || moves.some(n => !Number.isInteger(n) || n < 0 || n > 11))
    throw Error("Choose one or more moves from 0 to 11.");
  const reader = work + "/replay";
  init(reader, "replay", ["Look"], { archive: resolve(archive) });
  write(reader + "/src/Look.antt", [
    "from Prim.Native.Nat use ℕ", "from std.List use List, [], ◌∷◌",
    "from std.Option use Option, some, none", "from archive.Receipt use earlier, thrown",
    "abbrev pub seen : List (Option ℕ × List (List ℕ × ℕ))",
    "seen = [ " + moves.map(n => "(thrown " + n + ", earlier " + n + ")").join(", ") + " ]", ""
  ].join("\n"));
  const term = run([...normal, "src/Look.antt", "seen"], reader).out;
  // A display only. The receiver checks selected moments with refl.
  const stacks = [...term.matchAll(/\((?:some (\d+)|none), ((?:\((?:\d+ ∷ )+\[\], \d+\) ∷ )*\[\])\) ∷ /gu)];
  if (stacks.length !== moves.length) throw Error("Unexpected nf display " + term.slice(0, 150));
  for (const [k, match] of stacks.entries()) {
    const stack = [...match[2]!.matchAll(/\(((?:\d+ ∷ )+)\[\], (\d+)\)/gu)].map(f =>
      String.fromCharCode(...f[1]!.match(/\d+/g)!.map(Number)) + ":" + f[2]);
    console.log("Move " + moves[k] + "  " + (stack.join("  ←  ") || "(no frames)") +
      (match[1] ? "  uncaught " + match[1] : ""));
  }
}
if (import.meta.main) {
  const [archive, ...moves] = Bun.argv.slice(2);
  if (!archive) throw Error("Pass the archive folder printed by run.ts and the moves to display.");
  rewind(archive, moves.map(Number));
}
