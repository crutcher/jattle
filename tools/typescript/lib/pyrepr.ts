/**
 * Python's `repr`, for ports whose output shows values as the Python tool printed them (#829): a
 * string's (`'a\n'`), a bytes object's (`b'\xff'`), and lists and tuples of them and of integers.
 */

/** Python's `str.isprintable` on one character: not a control, format, surrogate, private-use,
 * unassigned or separator character, but the space. */
const PRINTABLE = /^[\p{L}\p{M}\p{N}\p{P}\p{S} ]$/u;

/** Python's `repr` of a string. */
export function pyRepr(s: string): string {
  const quote = s.includes("'") && !s.includes('"') ? '"' : "'";
  let out = quote;
  for (const ch of s) {
    const c = ch.codePointAt(0) ?? 0;
    if (ch === "\\" || ch === quote) out += `\\${ch}`;
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else if (PRINTABLE.test(ch)) out += ch;
    else if (c < 0x100) out += `\\x${c.toString(16).padStart(2, "0")}`;
    else if (c < 0x10000) out += `\\u${c.toString(16).padStart(4, "0")}`;
    else out += `\\U${c.toString(16).padStart(8, "0")}`;
  }
  return out + quote;
}

/** Python's `repr` of a bytes object. */
export function pyBytesRepr(bytes: Uint8Array | number[]): string {
  const bs = [...bytes];
  const quote = bs.includes(0x27) && !bs.includes(0x22) ? '"' : "'";
  let out = "b" + quote;
  for (const b of bs) {
    const ch = String.fromCharCode(b);
    if (ch === "\\" || ch === quote) out += `\\${ch}`;
    else if (b === 0x0a) out += "\\n";
    else if (b === 0x0d) out += "\\r";
    else if (b === 0x09) out += "\\t";
    else if (b < 0x20 || b >= 0x7f) out += `\\x${b.toString(16).padStart(2, "0")}`;
    else out += ch;
  }
  return out + quote;
}

export type PyValue = string | number | PyValue[] | { tuple: PyValue[] };

/** A tuple, for `pyValue`. */
export const tuple = (...items: PyValue[]): PyValue => ({ tuple: items });

/** Python's `repr` of a list, tuple, string or integer, as `print` shows a list of tuples. */
export function pyValue(v: PyValue): string {
  if (typeof v === "string") return pyRepr(v);
  if (typeof v === "number") return String(v);
  if (Array.isArray(v)) return `[${v.map(pyValue).join(", ")}]`;
  const items = v.tuple.map(pyValue);
  return items.length === 1 ? `(${items[0]},)` : `(${items.join(", ")})`;
}
