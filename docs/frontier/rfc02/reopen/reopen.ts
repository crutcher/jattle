// Lines on stdin work the same as commands typed at a terminal.
import { createInterface } from "node:readline";
import { Recording } from "./file";
import { Walk } from "./walk";

async function main() {
  const args = Bun.argv.slice(2), verify = args.includes("--verify");
  const files = args.filter(s => s !== "--verify");
  if (files.length !== 1) throw Error("reopen.ts CRASH [--verify]");
  const tape = new Recording(files[0]!);
  try {
    if (verify) {
      const seconds = tape.verify();
      console.log(`Replayed ${tape.header.moves} moves from boot in ${seconds.toFixed(3)} s. All ${tape.cuts.roots.length} checkpoints agree.`);
    }
    const walk = new Walk(tape);
    console.log(walk.display());
    const terminal = !!process.stdin.isTTY;
    const reader = createInterface({ input: process.stdin, output: process.stdout, terminal, prompt: "reopen> " });
    if (terminal) reader.prompt();
    for await (const line of reader) {
      if (line.trim() === "quit") break;
      try { console.log(walk.command(line)); }
      catch (e) { console.error((e as Error).message); if (!terminal) process.exitCode = 1; }
      if (terminal) reader.prompt();
    }
    reader.close();
  } finally { tape.close(); }
}

if (import.meta.main) main().catch(e => { console.error(e.message); process.exitCode = 1; });
