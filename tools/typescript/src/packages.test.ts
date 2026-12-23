import { afterAll, beforeAll, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readlinkSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { gunzipSync, gzipSync } from "node:zlib";
import { read, sha256 } from "../lib/packages/archive.ts";
import type { Run } from "../lib/packages/verify.ts";
import { type Environment, main } from "./packages.ts";

const COMMIT = "a".repeat(40);

type Entry = Record<string, unknown>;

const version = (number = "0.1.0", deps: Record<string, string> = {}, more: Entry = {}): Entry => ({
  version: number,
  archive_sha256: "0".repeat(64),
  verdict: "pending",
  yanked: "",
  rattle: COMMIT,
  dependencies: deps,
  ...more,
});

/** A registry that holds its packages in a dictionary and remembers what it was sent. */
let packages: Record<string, Entry[]> = {};
let archives: Record<string, Uint8Array> = {};
let kinds: Record<string, string> = {};
let posts: { path: string; token: string; body: Uint8Array }[] = [];
let server: ReturnType<typeof Bun.serve>;
let url = "";
let temp = "";
let here = "";
let out: string[] = [];
let err: string[] = [];
let env: Environment;

beforeAll(() => {
  server = Bun.serve({
    port: 0,
    hostname: "127.0.0.1",
    async fetch(request) {
      const path = new URL(request.url).pathname;
      if (request.method === "POST") {
        const token = request.headers.get("Authorization") ?? "";
        const body = await request.bytes();
        posts.push({ path, token, body });
        if (path !== "/api/v1/publish") return Response.json({ ok: true });
        if (token !== "Bearer secret-token") return Response.json({ error: "this needs a token" }, { status: 401 });
        const { manifest } = read(body);
        packages[manifest.name] = [version(manifest.version, {}, { archive_sha256: sha256(body) })];
        archives[manifest.name.replace("/", ".")] = body;
        return Response.json({ new: true }, { status: 201 });
      }
      if (path.startsWith("/dl/")) {
        const found = archives[path.split("/")[2] ?? ""];
        return found ? new Response(new Uint8Array(found)) : new Response("", { status: 404 });
      }
      if (path === "/api/v1/packages") {
        return Response.json({ packages: Object.keys(packages).map((name) => ({ name, kind: kinds[name] })) });
      }
      const name = path.replace("/api/v1/packages/", "");
      const versions = packages[name];
      if (!versions) return Response.json({ error: "There is no such package." }, { status: 404 });
      return Response.json({ name, kind: kinds[name], latest: versions[0]?.["version"], versions });
    },
  });
  url = `http://127.0.0.1:${server.port}`;
});
afterAll(() => void server.stop(true));
beforeEach(() => {
  if (temp) rmSync(temp, { recursive: true, force: true });
  temp = mkdtempSync(join(tmpdir(), "packages-"));
  here = join(temp, "work");
  mkdirSync(here);
  [packages, archives, kinds, posts, out, err] = [{}, {}, {}, [], [], []];
  env = {
    cwd: here,
    env: { HOME: join(temp, "home"), MASTON_REGISTRY: url },
    out: (l) => out.push(l),
    err: (l) => err.push(l),
  };
});
afterAll(() => rmSync(temp, { recursive: true, force: true }));

function put(name: string, text: string): void {
  mkdirSync(dirname(join(here, name)), { recursive: true });
  writeFileSync(join(here, name), text);
}

function thing(dir = ".", name = "acme/thing"): void {
  put(join(dir, "src/lib.rt"), "fn f() {}\n");
  put(
    join(dir, "maston.toml"),
    `[package]\nname = "${name}"\nversion = "0.1.0"\ndescription = "A thing"\nlicense = "MIT"\n\n` +
      `[toolchain]\nrattle = "${COMMIT}"\nrules = "0.1.0"\n`,
  );
}

async function fails(...argv: string[]): Promise<string> {
  const before = err.length;
  expect(await main(argv, env)).toBe(1);
  const last = err.at(-1) ?? "";
  expect(err.length).toBeGreaterThan(before);
  expect(last.startsWith("packages: ")).toBe(true);
  expect(last).not.toContain("\n");
  return last;
}

test("publish twice", async () => {
  thing();
  expect(await main(["publish", "--dry-run"], env)).toBe(0);
  expect(out.at(-1)).toStartWith("would publish acme/thing 0.1.0  ");
  expect(posts).toEqual([]);
  expect(await fails("publish")).toContain("needs a token");
  const file = join(temp, "home/.config/maston/token");
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, "secret-token\n");
  expect(await main(["publish"], env)).toBe(0);
  expect(out.at(-1)).toBe("published acme/thing 0.1.0");
  expect(err.at(-1)).toBe(`packages: using the token in ${file}`);
  expect([...out, ...err].join("\n")).not.toContain("secret-token");
  expect(await main(["publish"], env)).toBe(0);
  expect(out.at(-1)).toBe("already published acme/thing 0.1.0");
  expect(posts.length).toBe(1);
  put("src/lib.rt", "fn g() {}\n");
  expect(await fails("publish")).toContain("never changes");
  env.env["MASTON_TOKEN"] = "wrong";
  packages = {};
  expect(await fails("publish")).toContain("acme/thing 0.1.0: the registry answered 401: this needs a token");
});

test("the same tar, compressed by maston's Python, is already published", async () => {
  thing();
  env.env["MASTON_TOKEN"] = "secret-token";
  expect(await main(["pack", "-o", "a.tar.gz"], env)).toBe(0);
  const theirs = new Uint8Array(gzipSync(gunzipSync(readFileSync(join(here, "a.tar.gz"))), { level: 1 }));
  packages["acme/thing"] = [version("0.1.0", {}, { archive_sha256: sha256(theirs) })];
  archives["acme.thing"] = theirs;
  expect(await main(["publish"], env)).toBe(0);
  expect(out.at(-1)).toBe("already published acme/thing 0.1.0");
  expect(posts).toEqual([]);
  put("src/lib.rt", "fn g() {}\n");
  expect(await fails("publish")).toContain("never changes");
});

function members(): void {
  const all = { top: '["//mid"]', mid: '["//base"]', base: "[]", lone: "[]" };
  for (const [name, deps] of Object.entries(all)) {
    put(`${name}/src/lib.rt`, "fn f() {}\n");
    put(`${name}/BUILD.bazel`, `rattle_library(name = "${name}", deps = ${deps})\n`);
  }
  put("LICENSE", "MIT\n");
  const listed = Object.keys(all).map((n) => `${n} = "${n}"\n`).join("");
  put(
    "maston-workspace.toml",
    `[workspace]\nscope = "acme"\nversion = "0.1.0"\nlicense = "MIT"\nlicense_files = ["LICENSE"]\n` +
      `rattle = "${COMMIT}"\n[members]\n${listed}`,
  );
}

const published = () => posts.map((p) => read(p.body).manifest.name);

test("a workspace, given or found, publishes in order", async () => {
  members();
  env.env["MASTON_TOKEN"] = "secret-token";
  expect(await main(["publish", "--workspace", "maston-workspace.toml", "--only", "acme/mid"], env)).toBe(0);
  expect(published()).toEqual(["acme/base", "acme/mid"]);
  expect([...read(posts[0]!.body).files.keys()]).toContain("LICENSE");
  expect(await main(["publish"], env)).toBe(0);
  expect(published().slice(2)).toEqual(["acme/top", "acme/lone"]);
  await fails("publish", "--only", "nothing");
  expect(await fails("publish", "--only", ",")).toContain("--only names no member");
  expect(await fails("publish", ".", "--workspace", "maston-workspace.toml")).toContain("not both");
  expect(await main(["pack", "--member", "top"], env)).toBe(0);
  expect(existsSync(join(here, "acme.top-0.1.0.tar.gz"))).toBe(true);
  expect(await fails("pack")).toContain("--workspace and --member go together");
});

test("a folder with a maston.toml is a package, not a workspace", async () => {
  members();
  thing();
  expect(await main(["publish", "--dry-run"], env)).toBe(0);
  expect(out).toEqual([expect.stringContaining("would publish acme/thing 0.1.0")]);
  expect(await fails("publish", "--only", "mid")).toContain("--only needs --workspace");
});

test("pack, and what goes wrong", async () => {
  thing("p");
  expect(await main(["pack", "p", "-o", "./out.tar.gz"], env)).toBe(0);
  const data = readFileSync(join(here, "out.tar.gz"));
  expect(read(data).manifest.name).toBe("acme/thing");
  expect(out).toEqual([`out.tar.gz  ${data.length} bytes  sha256 ${sha256(data)}`]);
  expect(await fails("pack", "nowhere")).toContain("there is no nowhere/maston.toml");
  env.env["MASTON_TOKEN"] = "secret-token";
  expect(await fails("publish", "p", "--registry", "ftp://etc")).toContain("registry URL");
});

test("add, new and sync reach their code", async () => {
  expect(await fails("add", "../x")).toContain("isn't a package name");
  expect(await fails("add", "acme/thing")).toContain("404: There is no such package.");
  expect(await fails("add", "acme/thing", "--registry", "http://127.0.0.1:1")).toContain("can't reach");
  expect(await fails("new", "acme/thing", "--rattle", "nowhere")).toContain("has no MODULE.bazel");
  expect(await fails("sync")).toContain("there is no maston.toml");
});

test("usage errors exit with 2", async () => {
  for (const argv of [[], ["search", "x"], ["add"], ["pack", "a", "b"], ["pack", "--nope"], ["verify", "--jobs", "x", "--all"]]) {
    expect(await main(argv, env)).toBe(2);
    expect(err.at(-1)).toStartWith("packages: ");
  }
});

/** A Bazel that passes everything, and says which workspaces built which package. */
function fake(ran: { cwd: string; command: string[] }[]): Run {
  return async (command, cwd) => {
    ran.push({ cwd, command });
    if (command[0] !== "git") await Bun.sleep(5);
    return { code: 0, stdout: command[0] === "git" ? COMMIT : "{}", stderr: "" };
  };
}

function registered(names: string[], deps: Record<string, Record<string, string>> = {}): void {
  put("rattle/MODULE.bazel", "");
  env.env["RATTLE"] = "rattle";
  env.env["MASTON_TOKEN"] = "secret-token";
  for (const name of names) {
    thing(`p/${name}`, name);
    packages[name] = [version("0.1.0", deps[name])];
  }
}

async function archive(names: string[]): Promise<void> {
  for (const name of names) {
    expect(await main(["pack", `p/${name}`, "-o", "a.tar.gz"], env)).toBe(0);
    archives[name.replace("/", ".")] = readFileSync(join(here, "a.tar.gz"));
  }
}

const built = (ran: { command: string[] }[]) =>
  ran.filter((r) => r.command.includes("build") && !r.command.includes("//:probe")).map((r) => r.command.at(-1));

test("verify --all, in dependency order", async () => {
  registered(["acme/a", "acme/b", "acme/c"], { "acme/a": { "acme/b": "0.1.0" } });
  await archive(["acme/a", "acme/b", "acme/c"]);
  packages["acme/c"] = [version("0.1.0", {}, { verdict: "proved" })];
  const ran: { cwd: string; command: string[] }[] = [];
  env.run = fake(ran);
  expect(await main(["verify", "--all", "--work", "w", "--cpus", "0-3"], env)).toBe(0);
  expect(built(ran)).toEqual(["@acme.b//:b", "@acme.a//:a"]);
  expect(ran.filter((r) => r.command.includes("--jobs=6")).length).toBe(4);
  expect(new Set(ran.map((r) => r.cwd))).toEqual(new Set([join(here, "w/check")]));
  expect(posts.map((p) => p.path)).toEqual(["b", "a"].map((c) => `/api/v1/packages/acme/${c}/0.1.0/record`));
  expect(err).toContain("acme/b 0.1.0: proved");

  posts = [];
  out = [];
  expect(await main(["verify", "acme/c", "--no-upload", "--work", "w"], env)).toBe(0);
  expect(out.join("\n")).toContain('"verdict": "proved"');
  expect(posts).toEqual([]);
  await fails("verify");
  expect(await fails("verify", "acme/c", "--all")).toContain("give a package or --all");
  expect(await fails("verify", "--all", "--jobs", "0")).toContain("--jobs has to be at least 1");
  expect(await fails("verify", "--all", "--parallel", "0")).toContain("--parallel has to be at least 1");
});

test("verify --parallel: a work folder each, one disk cache, one queue", async () => {
  const names = ["acme/a", "acme/b", "acme/c"];
  registered(names);
  await archive(names);
  const ran: { cwd: string; command: string[] }[] = [];
  env.run = fake(ran);
  expect(await main(["verify", "--all", "--work", "w", "--parallel", "2", "--jobs", "4"], env)).toBe(0);
  expect(built(ran).sort()).toEqual(["@acme.a//:a", "@acme.b//:b", "@acme.c//:c"]);
  expect(new Set(ran.map((r) => r.cwd))).toEqual(new Set([join(here, "w/w1/check"), join(here, "w/w2/check")]));
  expect(readlinkSync(join(here, "w/w1/disk-cache"))).toBe("../disk-cache");
  expect(ran.filter((r) => r.command.includes("--jobs=4")).length).toBe(6);
  expect(posts.length).toBe(3);
  expect(await main(["verify", "--all", "--work", "w", "--parallel", "2"], env)).toBe(0);
});

test("one package's failure doesn't stop the rest", async () => {
  registered(["acme/a", "acme/b"]);
  await archive(["acme/b"]);
  env.run = fake([]);
  expect(await main(["verify", "--all", "--work", "w"], env)).toBe(1);
  expect(err.find((l) => l.startsWith("packages: acme/a 0.1.0: "))).toContain("404");
  expect(err).toContain("acme/b 0.1.0: proved");
});

test("a workspace with a theory publishes it before the crate that uses it", async () => {
  put("six/antt-project.json", '{"name": "acme_six"}');
  put("six/src/Lib.antt", "-- l\n");
  put("top/src/lib.rt", "fn f() {}\n");
  put(
    "top/BUILD.bazel",
    'rattle_logic(name = "logic", libraries = {"//six": "acme_six"})\nrattle_library(name = "top", logic = ":logic")\n',
  );
  put(
    "maston-workspace.toml",
    `[workspace]\nscope = "acme"\nversion = "0.1.0"\nlicense = "MIT"\nrattle = "${COMMIT}"\n` +
      `[members]\ntop = "top"\n[theories]\nsix = "six"\n`,
  );
  env.env["MASTON_TOKEN"] = "secret-token";
  expect(await main(["publish", "--only", "top"], env)).toBe(0);
  expect(published()).toEqual(["acme/six", "acme/top"]);
});

test("new --theory, add and sync, from the command line", async () => {
  put("rattle/MODULE.bazel", "");
  mkdirSync(join(here, "rattle/antt/lib"), { recursive: true });
  for (const words of [["init", "-q"], ["add", "."], ["commit", "-qm", "m"]]) {
    Bun.spawnSync(["git", "-C", join(here, "rattle"), "-c", "user.name=t", "-c", "user.email=t@t", ...words], {
      env: { PATH: process.env["PATH"] ?? "", HOME: here, GIT_CONFIG_NOSYSTEM: "1" },
    });
  }
  expect(await main(["new", "acme/six", "--theory", "--rattle", "rattle"], env)).toBe(0);
  expect(existsSync(join(here, "six/antt-project.json"))).toBe(true);
  rmSync(join(here, "six/.maston"), { recursive: true });
  env.env["RATTLE"] = join(here, "rattle");
  expect(await main(["sync", "six"], env)).toBe(0);
  expect(out.at(-1)).toBe("wrote six/antt-project.json, and what it mounts to six/.maston/");
  expect(existsSync(join(here, "six/.maston/antt/lib"))).toBe(true);
});

test("verify --all passes over the rules, and a theory comes before the crate that uses it", async () => {
  registered(["acme/a"]);
  packages["acme/a"] = [version("0.1.0", {}, { theories: { "acme/t": "0.1.0" } })];
  packages["acme/t"] = [version()];
  packages["maston/rules"] = [version()];
  [kinds["maston/rules"], kinds["acme/t"]] = ["rules", "theory"];
  env.run = fake([]);
  // Neither has an archive here, so each that is tried says so.
  expect(await main(["verify", "--all", "--work", "w"], env)).toBe(1);
  expect(err.filter((l) => l.startsWith("verifying "))).toEqual(["verifying acme/t 0.1.0", "verifying acme/a 0.1.0"]);
});
