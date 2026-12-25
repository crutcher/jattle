import { describe, expect, test } from "bun:test";
import { pyText, textLines } from "../lib/pipes.ts";

const streamOf = (parts: string[]) =>
  new ReadableStream<Uint8Array>({
    start(controller) {
      for (const p of parts) controller.enqueue(new TextEncoder().encode(p));
      controller.close();
    },
  });

describe("text lines", () => {
  test("universal newlines, across chunks", async () => {
    const stream = streamOf(["a\r", "\nb\rc", "\r", "d\n", "e"]);
    const readline = textLines(stream);
    const got: string[] = [];
    for (let line = await readline(); line !== ""; line = await readline()) got.push(line);
    expect(got).toEqual(["a\n", "b\n", "c\n", "d\n", "e"]);
  });

  test("a character split across chunks, and a \\r at the very end", async () => {
    const bytes = new TextEncoder().encode("\u00e9x\r");
    const stream = new ReadableStream<Uint8Array>({
      start(controller) {
        controller.enqueue(bytes.slice(0, 1));
        controller.enqueue(bytes.slice(1));
        controller.close();
      },
    });
    const readline = textLines(stream);
    expect([await readline(), await readline()]).toEqual(["\u00e9x\n", ""]);
  });
});

describe("whole outputs", () => {
  test("decoded with universal newlines", () => {
    expect(pyText(new TextEncoder().encode("a\r\nb\rc\n\u00e9"))).toBe("a\nb\nc\n\u00e9");
  });
});
