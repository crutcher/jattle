/**
 * Tests of tools/shell/lower_probe.sh (#794): that its answers are JuliaLowering's, by the oracle's path.
 * They need the reference Julia, and are skipped without it. (Ported from
 * tools/python/lower_probe_test.py, #2005.)
 */
import { expect, test } from "bun:test";
import { join } from "node:path";
import { environment, runScript, ScratchTree } from "../lib/script_test.ts";
import { juliaVersion, referenceJulia, ROOT } from "../lib/toolkit.ts";

const PROBE = join(ROOT, "tools/shell/lower_probe.sh");

/** The probe's run, with the variable that makes Julia lower with flisp set, which it must ignore. */
const probe = (...args: string[]) => runScript([PROBE, ...args], { env: environment({ JULIA_USE_FLISP_LOWERING: "1" }) });

test("a wrong command line is refused", () => {
  for (const args of [[], ["--known", "x"], ["-e"], ["--known", "q", "-e", "q"], ["/no/such/file.jl"]]) {
    expect(probe(...args).status, args.join(" ")).toBe(2);
  }
});

test.skipIf(juliaVersion() !== referenceJulia())("each program has its own answer (needs the reference Julia)", () => {
  const tree = new ScratchTree("lower-probe-");
  try {
    const file = tree.write("loop.jl", "for i in 1:3\n    x = i\nend\n");
    // One run, since starting Julia is most of the time. A label starts each program's answer.
    const run = probe(file, "--known", "x", file, "-e", "g(; a=1, a=2)", "-e", "&x", "-e", 'println("L: 100%")', "-e", "x = 1\ny = 2", "-e", "x = ", "-e", "");
    expect(run.status, run.stderr).toBe(0);
    const text = run.stdout.replaceAll(`${file}: `, "-e: ");
    const [quiet, warned, repeated, invalid, prints, two, unfinished, nothing] = text.split("-e: ").slice(1) as string[];

    // A soft scope warns only when the global exists.
    expect(quiet?.startsWith("L:i,x W: E:-\nCodeInfo("), quiet).toBe(true);
    expect(warned?.startsWith("L:i,x W:x E:-\nwarning: Assignment to `x` in soft scope"), warned).toBe(true);
    // JuliaLowering's words: flisp says `keyword argument "a" repeated in call to "g"`, and `invalid syntax &x`.
    expect(repeated?.startsWith("L: W: E:repeated\nsyntax: repeated keyword argument name\n"), repeated).toBe(true);
    expect(invalid?.startsWith("L: W: E:invalid\nsyntax: invalid syntax: unknown form `&`"), invalid).toBe(true);
    // What the program prints isn't in the answer, and its text comes through as written.
    expect(prints?.startsWith("L: W: E:-\nCodeInfo("), prints).toBe(true);
    expect(prints).toContain('("L: 100%")');
    // Not one whole expression: an error, never an empty answer that looks like a pass.
    expect(two?.startsWith("error\n"), two).toBe(true);
    expect(unfinished?.startsWith("error\n"), unfinished).toBe(true);
    expect(nothing).toBe("L: W: E:-\nnothing\n");
  } finally {
    tree.remove();
  }
}, 120_000);
