// Tests of tools/typescript/lib/output.ts (#1844): a pipe whose reader waits gets the whole output, past
// one pipe buffer (64 KiB), though the tool exits at once.
import { expect, test } from "bun:test";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ROOT } from "../lib/toolkit.ts";

const BIG = 300_000; // bytes, well past one pipe buffer

/** The byte count a reader that waits half a second gets from `command` through a pipe. */
function piped(command: string): number {
  const run = spawnSync("sh", ["-c", `${command} | { sleep 0.5; wc -c; }`], { encoding: "utf8" });
  expect(run.status).toBe(0);
  return Number(run.stdout.trim());
}

test("writeOut and writeErr give a slow pipe every byte, then the tool exits", () => {
  const dir = mkdtempSync(join(tmpdir(), "output_test-"));
  const script = join(dir, "big.ts");
  writeFileSync(
    script,
    `import { writeErr, writeOut } from ${JSON.stringify(join(ROOT, "tools/typescript/lib/output.ts"))};\n` +
      `const big = "x".repeat(${BIG});\n` +
      `if (process.argv[2] === "err") writeErr(big); else writeOut(Buffer.from(big, "latin1"));\nprocess.exit(0);\n`,
  );
  expect(piped(`bun ${script}`)).toBe(BIG);
  expect(piped(`bun ${script} err 2>&1 >/dev/null`)).toBe(BIG);
  rmSync(dir, { recursive: true });
});

test("compare.ts normalize gives a slow pipe its whole output", () => {
  const program = join(ROOT, "tests/conformance/fixed/prime_after_closer.jl");
  const input = `python3 -c "import sys; sys.stdout.write(('x' * 70 + '\\n') * 5000)"`;
  expect(piped(`${input} | bun ${join(ROOT, "tools/typescript/src/compare.ts")} normalize ${program}`)).toBe(71 * 5000);
});
