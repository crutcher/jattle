/**
 * Archives: packing a crate's folder, and checking an archive that someone else packed. The tar headers are plain ustar, written and read here.
 */
import { createHash } from "node:crypto";
import { lstatSync, readdirSync, readFileSync, readlinkSync, realpathSync, statSync, type Stats } from "node:fs";
import { basename, dirname, join, relative, resolve, sep } from "node:path";
import { gunzipSync, gzipSync } from "node:zlib";

import { byCodePoint, generated, type Manifest, ManifestError, parse, toToml } from "./manifest.ts";

/** The folders that a package of each kind may have. */
const FOLDERS: Record<string, string[]> = { library: ["src", "specs", "lemmas", "proofs"], theory: ["src"], rules: [] };
const ANTT_ONLY = new Set(["specs", "lemmas", "proofs"]);
const BUILD_FILES = new Set(["BUILD", "BUILD.bazel", "WORKSPACE", "WORKSPACE.bazel", "MODULE.bazel", "REPO.bazel"]);
/** What a license asks to go along with the text. A folder may have one of its own. */
const LEGAL = /^(LICENSE|NOTICE|COPYING)[A-Za-z0-9._-]*$/;
const BLOCK = 512;

export interface Limits {
  bytes: number;
  files: number;
}

/** AnTT's translation of Mathlib is 350 MB in 11,000 files. */
export const LIMITS: Limits = { bytes: 512 * 1024 * 1024, files: 50_000 };

/**
 * The most that an archive within the limits can inflate to: the files, and for each a header, padding and a pax header
 * of two blocks; and the end of the archive.
 */
export const mostTar = (limits: Limits) => limits.bytes + limits.files * 4 * BLOCK + 20 * BLOCK;

const over = (limits: Limits) => new ArchiveError(`the package is over ${limits.bytes >> 20} MB or ${limits.files} files`);

export class ArchiveError extends Error {
  override name = "ArchiveError";
}

export function sha256(data: Uint8Array): string {
  return createHash("sha256").update(data).digest("hex");
}

export function integrity(data: Uint8Array): string {
  return "sha256-" + createHash("sha256").update(data).digest("base64");
}

function checkPath(name: string, kind: string): void {
  const parts = name.split("/");
  const plain = name === "." || parts.every((p) => p !== "" && p !== ".");
  if (name.startsWith("/") || parts.includes("..") || name.includes("\\") || !plain) {
    throw new ArchiveError(`${JSON.stringify(name)} isn't a plain relative path`);
  }
  if (/[\x00-\x1f]/.test(name)) throw new ArchiveError(`${JSON.stringify(name)} has a control character`);
  if (
    ["MODULE.bazel", "BUILD.bazel", "maston.toml", "README.md"].includes(name) ||
    (kind !== "rules" && name === "PROOFS.md") ||
    (parts.length === 1 && LEGAL.test(name) && !name.endsWith(".bzl")) ||
    (kind === "theory" && name === "antt-project.json") ||
    (kind === "rules" && name === "defs.bzl")
  ) {
    return;
  }
  const folder = parts[0]!;
  const folders = FOLDERS[kind] ?? [];
  if (parts.length < 2 || !folders.includes(folder)) {
    const places = [...folders.map((it) => `${it}/`), kind === "rules" ? "defs.bzl" : "PROOFS.md", "a README"].join(", ");
    throw new ArchiveError(`a ${kind} has no place for ${name}: only ${places} and a license`);
  }
  const last = parts.at(-1)!;
  const dot = last.lastIndexOf(".");
  const suffix = dot > 0 && dot < last.length - 1 ? last.slice(dot) : "";
  if (BUILD_FILES.has(last) || suffix === ".bzl") {
    throw new ArchiveError(`${name} is a build file, and a package can't have its own`);
  }
  if ((ANTT_ONLY.has(folder) || kind === "theory") && suffix !== ".antt" && !LEGAL.test(last)) {
    throw new ArchiveError(`${name}: ${folder}/ may hold only .antt files and licenses`);
  }
}

/** The ustar `name` and `prefix` of a path: a path over 100 bytes is split at a `/`. */
function splitName(name: string): [Buffer, Buffer] {
  const bytes = Buffer.from(name);
  if (bytes.includes(0)) throw new ArchiveError(`${JSON.stringify(name)} has a control character`);
  if (bytes.length <= 100) return [bytes, Buffer.alloc(0)];
  // The first `/` that leaves at most 100 bytes after it gives the shortest prefix.
  const slash = bytes.indexOf("/", bytes.length - 101);
  if (slash <= 0 || slash > 155 || slash === bytes.length - 1) {
    throw new ArchiveError(`${name} is too long a path for a tar archive`);
  }
  return [bytes.subarray(slash + 1), bytes.subarray(0, slash)];
}

/** The sum of a header's bytes, with its checksum field read as spaces. */
function checksum(block: Uint8Array): number {
  let sum = 0;
  for (let i = 0; i < BLOCK; i++) sum += i >= 148 && i < 156 ? 32 : block[i]!;
  return sum;
}

function header(name: string, size: number): Buffer {
  const [base, prefix] = splitName(name);
  const block = Buffer.alloc(BLOCK);
  const octal = (value: number, at: number, width: number): void => {
    block.write(value.toString(8).padStart(width - 1, "0") + "\0", at, "latin1");
  };
  base.copy(block, 0);
  octal(0o644, 100, 8);
  octal(0, 108, 8); // uid
  octal(0, 116, 8); // gid
  octal(size, 124, 12);
  octal(0, 136, 12); // mtime
  block.write("0", 156, "latin1");
  block.write("ustar\x0000", 257, "latin1");
  prefix.copy(block, 345);
  block.write(checksum(block).toString(8).padStart(6, "0") + "\0 ", 148, "latin1");
  return block;
}

const padded = (size: number): number => Math.ceil(size / BLOCK) * BLOCK;

/** The archive of these files. Equal files give equal bytes. */
export function write(files: Map<string, Uint8Array>): Uint8Array {
  const parts: Uint8Array[] = [];
  let length = 0;
  const add = (part: Uint8Array): void => {
    parts.push(part);
    length += part.length;
  };
  for (const name of [...files.keys()].sort(byCodePoint)) {
    const data = files.get(name)!;
    add(header(name, data.length));
    add(data);
    add(Buffer.alloc(padded(data.length) - data.length));
  }
  // Two empty blocks end the archive; the rest fills the record, as tar does.
  const record = 20 * BLOCK;
  add(Buffer.alloc(Math.ceil((length + 2 * BLOCK) / record) * record - length));
  // zlib writes a zero time and no name in the gzip header.
  return new Uint8Array(gzipSync(Buffer.concat(parts), { level: 9 }));
}

function lstat(path: string): Stats | undefined {
  try {
    return lstatSync(path);
  } catch {
    return undefined;
  }
}

function isFile(path: string): boolean {
  try {
    return statSync(path).isFile();
  } catch {
    return false;
  }
}

/** Where a symbolic link leads, even if nothing is there. */
function target(path: string): string {
  try {
    return realpathSync(path);
  } catch {
    return resolve(dirname(path), readlinkSync(path));
  }
}

/** Everything under `folder`, not following links to folders. */
function walk(folder: string): string[] {
  if (!lstat(folder)?.isDirectory()) return [];
  return readdirSync(folder, { withFileTypes: true }).flatMap((entry) => {
    const path = join(folder, entry.name);
    return entry.isDirectory() ? [path, ...walk(path)] : [path];
  });
}

/**
 * Packs a package's folder. Files outside the package's own folders are left out.
 *
 * A symbolic link becomes the file that it names, which has to lie in `root`, the repository (by default, the folder).
 * Of the links to folders, only `src` and the others at the top may be there.
 */
export function pack(
  folder: string,
  m: Manifest,
  options: { licenses?: string[]; root?: string } = {},
): Uint8Array {
  const files = new Map<string, Uint8Array>();
  const inside = realpathSync(options.root ?? folder);

  const isWithin = (to: string) => to === inside || to.startsWith(inside.endsWith(sep) ? inside : inside + sep);
  const refuseLinks = (path: string): void => {
    if (!lstat(path)?.isSymbolicLink()) return;
    const to = target(path);
    const within = isWithin(to);
    let folderLink = false;
    try {
      folderLink = statSync(path).isDirectory();
    } catch {
      // A link to nothing.
    }
    if (folderLink || !within) {
      throw new ArchiveError(`${path} is a symbolic link to a folder, or to something outside ${inside}`);
    }
  };
  const add = (name: string, path: string): void => {
    files.set(name, new Uint8Array(readFileSync(path)));
  };

  for (const d of FOLDERS[m.kind] ?? []) {
    // The folder itself may be a link to another of the repository, which is then read in its place.
    const given = join(folder, d);
    const to = lstat(given)?.isSymbolicLink() ? target(given) : given;
    const place = isWithin(to) && lstat(to)?.isDirectory() ? to : given;
    for (const path of [place, ...walk(place).sort(byCodePoint)]) {
      refuseLinks(path);
      if (isFile(path)) add(join(d, relative(place, path)), path);
    }
  }
  for (const name of ["README.md", m.kind === "rules" ? "defs.bzl" : "PROOFS.md"]) {
    const path = join(folder, name);
    refuseLinks(path);
    if (isFile(path)) add(name, path);
  }
  const own = readdirSync(folder)
    .filter((name) => LEGAL.test(name))
    .sort(byCodePoint)
    .map((name) => join(folder, name));
  own.forEach(refuseLinks);
  for (const path of [...(options.licenses ?? []), ...own]) {
    if (!isFile(path)) throw new ArchiveError(`${path} isn't a file`);
    add(basename(path), path);
  }
  files.set("maston.toml", new Uint8Array(Buffer.from(toToml(m))));
  for (const [name, text] of generated(m)) files.set(name, new Uint8Array(Buffer.from(text)));
  check(files);
  return write(files);
}

const utf8 = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

function decode(bytes: Uint8Array): string {
  try {
    return utf8.decode(bytes);
  } catch {
    throw new ArchiveError("the archive has text that isn't UTF-8");
  }
}

/** Refuses files that a package may not have, and build files that aren't what its manifest gives. */
export function check(files: Map<string, Uint8Array>): Manifest {
  const toml = files.get("maston.toml");
  if (!toml) throw new ArchiveError("the archive has no maston.toml");
  let m: Manifest;
  try {
    m = parse(decode(toml));
  } catch (e) {
    if (e instanceof ManifestError) throw new ArchiveError(e.message);
    throw e;
  }
  for (const name of files.keys()) checkPath(name, m.kind);
  const root = { library: ["src/lib.rt", "src/lib.rs"], theory: ["src/Lib.antt"], rules: ["defs.bzl"] }[m.kind] ?? [];
  if (!root.some((name) => files.has(name))) throw new ArchiveError(`a ${m.kind} needs a ${root[0]}`);
  for (const [name, text] of generated(m)) {
    const found = files.get(name);
    if (!found || !Buffer.from(text).equals(found)) {
      throw new ArchiveError(`${name} isn't the one that maston writes for this manifest`);
    }
  }
  return m;
}

function broken(why: string): ArchiveError {
  return new ArchiveError(`this isn't a .tar.gz archive: ${why}`);
}

/** A header's text field, which ends at its first NUL. */
function field(block: Buffer, at: number, width: number): Buffer {
  const bytes = block.subarray(at, at + width);
  const end = bytes.indexOf(0);
  return end < 0 ? bytes : bytes.subarray(0, end);
}

function number(block: Buffer, at: number, width: number): number {
  const text = field(block, at, width).toString("latin1").trim();
  if (!/^[0-7]+$/.test(text)) throw broken("a header has a bad number");
  return parseInt(text, 8);
}

/** The pax keys that change nothing that is kept here. */
const PAX_IGNORED = new Set(["mtime", "atime", "ctime", "uid", "gid", "uname", "gname"]);

/** The path that a pax extended header gives the next entry, if any. */
function paxPath(data: Buffer): string | undefined {
  let path: string | undefined;
  let at = 0;
  while (at < data.length) {
    const space = data.indexOf(" ", at);
    const length = space < 0 ? "" : data.toString("latin1", at, space);
    const end = at + Number(length);
    if (!/^[0-9]+$/.test(length) || end > data.length || end <= space + 1 || data[end - 1] !== 10) {
      throw broken("a bad pax header");
    }
    const record = data.subarray(space + 1, end - 1);
    const equals = record.indexOf("=");
    if (equals < 0) throw broken("a bad pax header");
    const key = record.toString("latin1", 0, equals);
    if (key === "path") path = decode(record.subarray(equals + 1));
    else if (!PAX_IGNORED.has(key)) throw new ArchiveError(`the archive has a pax ${JSON.stringify(key)}, which maston doesn't read`);
    at = end;
  }
  return path;
}

function inflate(data: Uint8Array, limits: Limits): Buffer {
  try {
    return gunzipSync(data, { maxOutputLength: mostTar(limits) });
  } catch (e) {
    const code = (e as { code?: string }).code;
    if (code === "ERR_BUFFER_TOO_LARGE") throw over(limits);
    throw broken(e instanceof Error ? e.message : String(e));
  }
}

function untar(tar: Buffer, limits: Limits): Map<string, Uint8Array> {
  const files = new Map<string, Uint8Array>();
  let total = 0;
  let at = 0;
  let longName: string | undefined;
  let extended = false;
  const empty = (block: Buffer): boolean => block.length === BLOCK && block.every((b) => b === 0);
  for (;;) {
    const block = tar.subarray(at, at + BLOCK);
    if (block.length < BLOCK) throw broken("it is cut short");
    if (empty(block)) {
      if (!empty(tar.subarray(at + BLOCK, at + 2 * BLOCK))) throw broken("it is cut short");
      if (extended) throw broken("a pax header with no file");
      return files;
    }
    if (number(block, 148, 8) !== checksum(block)) throw broken("a header has a bad checksum");
    const kind = String.fromCharCode(block[156]!);
    const size = number(block, 124, 12);
    at += BLOCK;

    let name = longName;
    if (name === undefined) {
      name = decode(field(block, 0, 100));
      // Only POSIX headers have a prefix: GNU ones keep other things there.
      const prefix = block.toString("latin1", 257, 263) === "ustar\0" ? decode(field(block, 345, 155)) : "";
      if (prefix) name = `${prefix}/${name}`;
    }
    const pax = kind === "x";
    if (!pax && (!(kind === "0" || kind === "\0") || name.endsWith("/"))) {
      throw new ArchiveError(`${name} isn't a plain file`);
    }
    if (pax) {
      if (extended) throw broken("two pax headers for one file");
      if (size > 2 * BLOCK) throw new ArchiveError("the archive has too long a pax header");
    } else {
      total += size;
      if (total > limits.bytes || files.size >= limits.files) throw over(limits);
    }
    if (at + padded(size) > tar.length) throw broken("it is cut short");
    const data = tar.subarray(at, at + size);
    at += padded(size);
    if (pax) {
      extended = true;
      longName = paxPath(data);
      continue;
    }
    if (files.has(name)) throw new ArchiveError(`${name} is there twice`);
    files.set(name, new Uint8Array(data));
    extended = false;
    longName = undefined;
  }
}

/** Unpacks an archive in memory, checking everything about it. */
export function read(data: Uint8Array, limits = LIMITS): { manifest: Manifest; files: Map<string, Uint8Array> } {
  const files = untar(inflate(data, limits), limits);
  return { manifest: check(files), files };
}
