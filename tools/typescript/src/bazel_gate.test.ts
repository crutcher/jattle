/**
 * Tests of tools/bazel, the Bazel slot gate, with a stand-in for Bazel and a home of its own: on a
 * machine with no ~/.cache/verne (a new one, or an agent's elsewhere, #1463) it makes the slot directory
 * and lets two builds run at once, without failing. (Ported from tools/python/bazel_gate_test.py, #2005.)
 */
import { afterEach, beforeEach, expect, test } from "bun:test";
import { existsSync, statSync } from "node:fs";
import { join } from "node:path";
import { environment, runScript, ScratchTree } from "../lib/script_test.ts";
import { ROOT } from "../lib/toolkit.ts";

const GATE = join(ROOT, "tools/bazel");
// Bazel's stand-in says which slot it ran in.
const BAZEL = '#!/bin/sh\necho "slot ${VERNE_BAZEL_SLOT:-none}: $*"\n';

let home: ScratchTree;
let slots: string;
let holders: ReturnType<typeof Bun.spawn>[];

beforeEach(() => {
  home = new ScratchTree("bazel-gate-");
  home.tool("bazel", BAZEL);
  slots = home.path(".cache/verne/bazel-slots");
  holders = [];
});

afterEach(() => {
  for (const h of holders) h.kill("SIGKILL");
  home.remove();
});

/** The gate's run; one that waits longer than `timeoutMs` (30 s unless given) is killed, so a broken gate fails rather than hangs. */
const gate = (args: string[], timeoutMs = 30_000) =>
  runScript([GATE, ...args], {
    env: environment({ HOME: home.dir, BAZEL_REAL: home.path("bazel") }, (k) => k.startsWith("VERNE_BAZEL_SLOT")),
    timeoutMs,
  });

/**
 * Takes slot i as a running build would, until the test ends: an flock on a descriptor that the shell
 * opens, then hands to the `sleep` it becomes, so the process the test kills is the one holding it
 * (`flock FILE CMD` would fork, and its child outlive the kill).
 */
async function hold(i: number) {
  const script = 'exec 9> "$1"; flock -n 9 || exit 1; echo held; exec sleep 600';
  const h = Bun.spawn(["sh", "-c", script, "hold", join(slots, `slot.${i}`)], { stdout: "pipe" });
  holders.push(h);
  const reader = (h.stdout as ReadableStream<Uint8Array>).getReader();
  const { value } = await reader.read();
  expect(new TextDecoder().decode(value)).toBe("held\n");
}

test("no slot directory is made and the build runs", () => {
  expect(existsSync(home.path(".cache"))).toBe(false);
  const run = gate(["build", "//x"]);
  expect([run.status, run.stdout, run.stderr]).toEqual([0, "slot 0: build //x\n", ""]);
  expect(statSync(slots).isDirectory()).toBe(true);
  expect(existsSync(join(slots, "slots"))).toBe(false);
});

test("with no count set, two run at once", async () => {
  home.mkdir(".cache/verne/bazel-slots");
  await hold(0);
  expect(gate(["test", "//x"]).stdout).toBe("slot 1: test //x\n");
  await hold(1);
  const waited = gate(["build", "//x"], 1500);
  expect(waited.timedOut).toBe(true);
  expect(waited.stderr).toContain("2 Bazel builds are running; waiting for a slot");
});

test("other commands pass without a slot", () => {
  const run = gate(["info"]);
  expect([run.status, run.stdout]).toEqual([0, "slot none: info\n"]);
  expect(existsSync(home.path(".cache"))).toBe(false);
});
