/**
 * Writing a tool's output so that a pipe gets all of it (#1844). `process.stdout.write` hands the bytes
 * to Bun to send later, and a `process.exit` right after it (every tool's `process.exit(main())`) drops
 * what a pipe hasn't taken yet: a reader that waits got at most 64 KiB, one pipe buffer. `writeOut` and
 * `writeErr` write synchronously, waiting while the pipe is full. `console.log` and `console.error` are
 * safe too; use these for bytes (latin1 output, no newline added) or text that must end as given.
 */
import { writeSync } from "node:fs";

const pause = new Int32Array(new SharedArrayBuffer(4));

type Sink = (fd: number, bytes: Uint8Array) => void;
let sink: Sink | null = null;

/** Runs `f` with what it writes through `writeOut` and `writeErr` kept, not written: for tests. */
export function capturing<T>(f: () => T): { result: T; out: Buffer; err: Buffer } {
  const parts: Record<number, Buffer[]> = { 1: [], 2: [] };
  const before = sink;
  sink = (fd, bytes) => void (parts[fd] ?? []).push(Buffer.from(bytes));
  try {
    const result = f();
    return { result, out: Buffer.concat(parts[1] ?? []), err: Buffer.concat(parts[2] ?? []) };
  } finally {
    sink = before;
  }
}

/** Every byte of `data` to the file descriptor `fd`, waiting (1 ms at a time) while a pipe is full. */
export function writeAll(fd: number, data: string | Uint8Array): void {
  const bytes = typeof data === "string" ? Buffer.from(data, "utf8") : data;
  if (sink !== null) return sink(fd, bytes);
  let at = 0;
  while (at < bytes.length) {
    try {
      at += writeSync(fd, bytes, at, bytes.length - at);
    } catch (e) {
      if ((e as NodeJS.ErrnoException).code !== "EAGAIN") throw e;
      Atomics.wait(pause, 0, 0, 1);
    }
  }
}

/** All of `data` to standard output, before the tool exits. */
export const writeOut = (data: string | Uint8Array) => writeAll(1, data);

/** All of `data` to standard error, before the tool exits. */
export const writeErr = (data: string | Uint8Array) => writeAll(2, data);
