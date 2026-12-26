import { copyFileSync, statSync } from "node:fs";
import { check, here, init, normal, run, work, write } from "./common";

// Print every field. nf's names depend on the imports in the producer.
// Shorten paths to aliases for the reader. No state is reconstructed in
// TypeScript. Equal.antt checks the entire record against the producer.
function freeze(source: string, value: string, destination: string) {
  const term = run([...normal, "src/Send.antt", value], source).out.trim();
  if (!term.startsWith("record {")) throw Error("Expected a state from nf");
  const body = term.replaceAll("julia.State.", "S.").replaceAll("julia.Names.", "N.")
    .replaceAll("std.Bool.", "B.").replaceAll("std.Option.", "").replaceAll("std.List.", "");
  const moves = value === "crash" ? run([...normal, "src/Send.antt", "moves"], source).out.trim() : "";
  const file = destination + "/src/" + (value === "cutoff" ? "Frozen" : "Failure") + ".antt";
  write(file, [
    "from std.List use [], ◌∷◌", "from std.Option use some, none",
    "use std.Bool as B", "use julia.Names as N", "use julia.State as S",
    ...(moves ? ["from Prim.Native.Nat use ℕ", "abbrev pub moves : ℕ", "moves = " + moves] : []),
    "abbrev pub saved : S.State", "saved =", "  " + body, ""
  ].join("\n"));
  return statSync(file).size;
}

export function transfer(source: string, julia: string) {
  const archive = work + "/archive";
  init(archive, "archive", ["Frozen", "Failure", "Keys", "Receipt"], { julia });
  const size = freeze(source, "cutoff", archive);
  const crashSize = freeze(source, "crash", archive);
  copyFileSync(here + "/reader/Keys.antt", archive + "/src/Keys.antt");
  copyFileSync(here + "/reader/Receipt.antt", archive + "/src/Receipt.antt");
  // Use a fresh process with no mount for the exporting project.
  check(archive);
  console.log("Restored " + size + " bytes at move 13. Ten more moves return 42.");
  console.log("Reopened " + crashSize + " bytes at the start of the failing call.");
  const comparison = work + "/comparison";
  init(comparison, "comparison", ["Equal"], { julia, needs: source, archive });
  copyFileSync(here + "/reader/Equal.antt", comparison + "/src/Equal.antt");
  check(comparison);
  console.log("Checked both round trips and the final state for equality.");
  console.log("Read earlier moves with nice -n 19 bun " + here + "/rewind.ts " + archive + " 10 6 1");
  return archive;
}
