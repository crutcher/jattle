/**
 * Reading a child process's output as Python's text mode does (#1948), for ports of tools that keep a
 * process running and read its answers a line at a time (`difftest`'s oracle and case server).
 *
 * - **`textLines(stream)`**: `readline()` on a `Popen(..., text=True)` pipe. UTF-8, with universal
 *   newlines: `\r\n` and a lone `\r` read as `\n`. Each call gives the next line with its `\n`, the rest
 *   at the end of the stream without one, and `""` once it has ended.
 * - **`pyText(bytes)`**: what `subprocess.run(..., text=True)` makes of a whole output: decoded, with
 *   the same newlines. Split it with `toolkit.ts`'s `splitLines` for `.splitlines()`.
 *
 * Not covered: Python stops on bytes that aren't UTF-8 (`UnicodeDecodeError`); these replace them.
 */

/** Python's universal newlines on decoded text. */
export const universalNewlines = (text: string) => text.replace(/\r\n?/g, "\n");

/** `subprocess.run(..., text=True)`'s decoding of a whole output. */
export const pyText = (bytes: Uint8Array) => universalNewlines(new TextDecoder().decode(bytes));

/** A `readline()` for `stream`, as Python's text mode reads it. */
export function textLines(stream: ReadableStream<Uint8Array>): () => Promise<string> {
  const reader = stream.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  let done = false;
  return async () => {
    for (;;) {
      // A `\r` at the end may be the start of a `\r\n`, so it waits for the next chunk, or the end.
      const at = buffer.indexOf("\n");
      if (at >= 0) {
        const line = buffer.slice(0, at + 1);
        buffer = buffer.slice(at + 1);
        return line;
      }
      if (done) {
        const line = buffer;
        buffer = "";
        return line;
      }
      const chunk = await reader.read().catch(() => ({ done: true as const, value: undefined }));
      let text: string;
      if (chunk.done || chunk.value === undefined) {
        done = true;
        text = buffer + decoder.decode();
      } else {
        text = buffer + decoder.decode(chunk.value, { stream: true });
      }
      const held = !done && text.endsWith("\r");
      buffer = universalNewlines(held ? text.slice(0, -1) : text) + (held ? "\r" : "");
    }
  };
}
