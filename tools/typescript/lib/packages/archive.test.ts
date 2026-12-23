import { afterEach, beforeEach, describe, expect, test } from "bun:test";
import { chmodSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { gunzipSync, gzipSync } from "node:zlib";

import { ArchiveError, check, integrity, pack, read, sha256, write } from "./archive.ts";
import { manifest } from "./manifest.ts";

const MANIFEST = manifest({
  name: "acme/thing", version: "1.0.0", description: "A thing", license: "MIT", rattle: "a".repeat(40),
});
const MOST_BYTES = 20 * 1024 * 1024;

let tmp: string;
let crate: string;

function put(name: string, content: string): void {
  mkdirSync(dirname(join(crate, name)), { recursive: true });
  writeFileSync(join(crate, name), content);
}

beforeEach(() => {
  tmp = mkdtempSync(join(tmpdir(), "archive-"));
  crate = join(tmp, "crate");
  put("src/lib.rt", "fn f() {}\n");
  put("specs/Lib.antt", "-- s\n");
  put("proofs/P.antt", "-- p\n");
  put("README.md", "# thing\n");
  put("LICENSE", "MIT\n");
  put("notes.txt", "left out\n");
});
afterEach(() => rmSync(tmp, { recursive: true, force: true }));

const bytes = (s: string): Uint8Array => new Uint8Array(Buffer.from(s));
const filesOf = (): Map<string, Uint8Array> => read(pack(crate, MANIFEST)).files;
const plus = (name: string, data = ""): Map<string, Uint8Array> => filesOf().set(name, bytes(data));

/** A tar header, with its checksum. */
function header(name: string, size: number, kind = "0", link = ""): Buffer {
  const block = Buffer.alloc(512);
  block.write(name, 0);
  block.write("0000644\0", 100);
  block.write(size.toString(8).padStart(11, "0") + "\0", 124);
  block.write(" ".repeat(8), 148);
  block.write(kind, 156);
  block.write(link, 157);
  block.write("ustar\x0000", 257);
  const sum = block.reduce((a, b) => a + b, 0);
  block.write(sum.toString(8).padStart(6, "0") + "\0 ", 148);
  return block;
}

function entry(name: string, data: Uint8Array | string, kind = "0", link = ""): Buffer {
  const body = Buffer.from(data);
  const whole = Buffer.alloc(Math.ceil(body.length / 512) * 512);
  body.copy(whole);
  return Buffer.concat([header(name, body.length, kind, link), whole]);
}

const raw = (...entries: Buffer[]): Uint8Array => gzipSync(Buffer.concat([...entries, Buffer.alloc(1024)]));

test("round trip and determinism", () => {
  const first = pack(crate, MANIFEST);
  utimesSync(join(crate, "src/lib.rt"), 1, 1);
  chmodSync(join(crate, "src/lib.rt"), 0o700);
  expect(pack(crate, MANIFEST)).toEqual(first);
  const { manifest: m, files } = read(first);
  expect(m).toEqual(MANIFEST);
  expect(files.get("src/lib.rt")).toEqual(bytes("fn f() {}\n"));
  expect(files.has("notes.txt")).toBe(false);
  for (const name of ["den.toml", "MODULE.bazel", "BUILD.bazel", "LICENSE", "README.md", "proofs/P.antt"]) {
    expect(files.has(name)).toBe(true);
  }
  expect(write(files)).toEqual(first);
  expect([...first.subarray(3, 8)]).toEqual([0, 0, 0, 0, 0]); // no name, no time
});

test("hashes", () => {
  expect(sha256(bytes("abc"))).toBe("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  expect(integrity(bytes("abc"))).toBe("sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0=");
});

test("long paths use the prefix, and what doesn't fit is refused", () => {
  const name = `src/${"d".repeat(90)}/é${"f".repeat(90)}.rt`;
  const files = plus(name, "x");
  expect(read(write(files)).files.get(name)).toEqual(bytes("x"));
  for (const long of [`src/${"f".repeat(101)}`, `src/${"d".repeat(160)}/f`]) {
    expect(() => write(plus(long))).toThrow("too long");
  }
});

test.each(["2", "1", "5", "6", "3", "L", "K", "g"])("refuses entries of kind %s", (kind) => {
  expect(() => read(raw(entry("src/lib.rt", "", kind, "/etc/passwd")))).toThrow("plain file");
});

test.each(["/etc/passwd", "../x", "src/../../x", "src//x.rt", "./src/x.rt", "src\\x.rt", "src/a\nb", "other/x", "src"])(
  "refuses the path %j",
  (name) => expect(() => read(write(plus(name)))).toThrow(ArchiveError),
);

test.each(["src/BUILD", "src/BUILD.bazel", "src/defs.bzl", "proofs/WORKSPACE", "src/MODULE.bazel", "src/REPO.bazel"])(
  "refuses its own build file %s",
  (name) => expect(() => check(plus(name))).toThrow("build file"),
);

test.each(["BUILD.bazel", "MODULE.bazel"])("refuses a changed %s", (name) => {
  const files = filesOf();
  files.set(name, Buffer.concat([files.get(name)!, Buffer.from("genrule()\n")]));
  expect(() => read(write(files))).toThrow("den writes");
});

test.each(["proofs/run.sh", "specs/x.rt", "lemmas/x"])("only .antt beside the source: %s", (name) => {
  put(name, "x");
  expect(() => pack(crate, MANIFEST)).toThrow("antt");
});

test("refuses duplicates", () => {
  expect(() => read(raw(entry("src/lib.rt", "a"), entry("src/lib.rt", "b")))).toThrow("twice");
});

describe("limits", () => {
  test("a file too large", () => {
    expect(() => read(raw(entry("src/lib.rt", new Uint8Array(MOST_BYTES + 1))))).toThrow("over");
  });
  test("an archive that inflates without end", () => {
    expect(() => read(gzipSync(Buffer.alloc(3 * MOST_BYTES)))).toThrow("over");
  });
  test("too many files", () => {
    const many = Array.from({ length: 5001 }, (_, i) => entry(`src/${i}`, ""));
    expect(() => read(raw(...many))).toThrow("over");
  });
});

test.each([bytes(""), bytes("nonsense"), new Uint8Array(gzipSync("nonsense".repeat(100)))])(
  "refuses garbage %#",
  (data) => expect(() => read(data)).toThrow(ArchiveError),
);

test("refuses truncated input and bad checksums", () => {
  const whole = pack(crate, MANIFEST);
  const tar = gunzipSync(whole);
  expect(() => read(whole.subarray(0, whole.length - 5))).toThrow(ArchiveError);
  for (const cut of [100, 512, 600, 1024]) expect(() => read(gzipSync(tar.subarray(0, cut)))).toThrow("cut short");
  tar[0] = tar[0]! ^ 1;
  expect(() => read(gzipSync(tar))).toThrow("checksum");
});

test("reads a pax path, and refuses other pax keys", () => {
  const record = (key: string, value: string): string => {
    const rest = ` ${key}=${value}\n`;
    let n = Buffer.byteLength(rest) + 1;
    while (n !== Buffer.byteLength(rest) + String(n).length) n = Buffer.byteLength(rest) + String(n).length;
    return n + rest;
  };
  const files = filesOf();
  const rest = [...files].map(([name, data]) => entry(name, data));
  const name = `src/é${"f".repeat(120)}.rt`;
  const pax = (body: string) => entry("x", body, "x");
  const archive = raw(...rest, pax(record("path", name) + record("mtime", "1.5")), entry("short", "y"));
  expect(read(archive).files.get(name)).toEqual(bytes("y"));
  for (const key of ["linkpath", "size", "GNU.sparse.major"]) {
    expect(() => read(raw(...rest, pax(record(key, "1")), entry("src/y", "")))).toThrow("pax");
  }
  expect(() => read(raw(...rest, pax("junk"), entry("src/y", "")))).toThrow(ArchiveError);
  expect(() => read(raw(...rest, pax(record("path", "src/y"))))).toThrow("no file");
});

test.each(["src/leak.rt", "README.md", "LICENSE-2", "lemmas"])("pack refuses the link out %s", (link) => {
  const outside = join(tmp, "outside");
  mkdirSync(join(outside, "dir"), { recursive: true });
  writeFileSync(join(outside, "secret"), "secret");
  writeFileSync(join(outside, "dir/x.antt"), "secret");
  rmSync(join(crate, link), { force: true });
  symlinkSync(join(outside, link === "lemmas" ? "dir" : "secret"), join(crate, link));
  expect(() => pack(crate, MANIFEST)).toThrow("symbolic link");
});

test("a link inside the root becomes its file", () => {
  writeFileSync(join(tmp, "shared"), "shared\n");
  symlinkSync(join(tmp, "shared"), join(crate, "src/shared.rt"));
  expect(read(pack(crate, MANIFEST, { root: tmp })).files.get("src/shared.rt")).toEqual(bytes("shared\n"));
  expect(() => pack(crate, MANIFEST)).toThrow("symbolic link");
});
