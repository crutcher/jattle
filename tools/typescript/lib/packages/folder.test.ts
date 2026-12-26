import { afterEach, beforeEach, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { integrity, sha256, write } from "./archive.ts";
import { FolderRegistry } from "./folder.ts";
import { generated, type Manifest, manifest, toToml } from "./manifest.ts";
import { Client } from "./registry.ts";

let folder = "";
let url = "";
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), "folder-"));
  url = pathToFileURL(folder).href;
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

const ROOTS: Record<string, string> = { library: "src/lib.rt", theory: "src/Lib.antt", rules: "defs.bzl" };

function archive(name: string, version = "0.1.0", more: Partial<Manifest> = {}, text = "x\n"): Uint8Array {
  const m = manifest({ name, version, description: `The ${name}`, license: "MIT", rattle: "a".repeat(40), ...more });
  const files = [...generated(m), ["maston.toml", toToml(m)], [ROOTS[m.kind], text]] as [string, string][];
  return write(new Map(files.map(([n, t]) => [n, new TextEncoder().encode(t)])));
}

const json = (path: string) => JSON.parse(readFileSync(join(folder, path), "utf8")) as Record<string, unknown>;

/** A registry with the rules, `acme/six` and the crate `acme/fold` above it. */
async function filled(): Promise<Client> {
  new FolderRegistry(url).init();
  const client = new Client(url);
  await client.publish(archive("maston/rules", "0.1.0", { kind: "rules" }));
  await client.publish(archive("acme/six", "0.1.0", { kind: "theory" }));
  await client.publish(archive("acme/fold", "0.1.0", { theories: { "acme/six": "0.1.0" } }));
  return client;
}

test("what is published can be read back, by this tool and in Bazel's format", async () => {
  const client = await filled();
  const [six, info] = [archive("acme/six", "0.1.0", { kind: "theory" }), await client.package("acme/six")];
  expect([info["kind"], info["latest"], info.versions[0]?.["archive_sha256"]]).toEqual(["theory", "0.1.0", sha256(six)]);
  expect(await client.download("acme.six", "0.1.0")).toEqual(six);
  expect((await client.packages()).map((it) => it["name"])).toEqual(["acme/fold", "acme/six", "maston/rules"]);
  expect([...(await client.resolve(new Map([["acme/fold", "0.1.0"]])))]).toEqual([["acme/fold", "0.1.0"], ["acme/six", "0.1.0"]]);

  expect(json("bazel/bazel_registry.json")).toEqual({});
  expect(json("bazel/modules/acme.six/metadata.json")).toEqual({ versions: ["0.1.0"], yanked_versions: {} });
  expect(json("bazel/modules/acme.six/0.1.0/source.json")).toEqual({ url: `${url}/dl/acme.six/0.1.0.tar.gz`, integrity: integrity(six) });
  expect(readFileSync(join(folder, "bazel/modules/acme.fold/0.1.0/MODULE.bazel"), "utf8")).toContain('bazel_dep(name = "acme.six"');
});

test("the same files are a registry wherever they are served", async () => {
  await filled();
  const server = Bun.serve({
    port: 0,
    hostname: "127.0.0.1",
    fetch(request) {
      const file = join(folder, new URL(request.url).pathname);
      if (existsSync(file) && statSync(file).isDirectory()) return new Response("<html>a listing</html>");
      return existsSync(file) ? new Response(new Uint8Array(readFileSync(file))) : new Response("", { status: 404 });
    },
  });
  try {
    const served = `http://127.0.0.1:${server.port}`;
    const client = new Client(served);
    expect((await client.packages()).length).toBe(3);
    expect((await client.package("acme/six")).versions.length).toBe(1);
    expect((await client.download("acme.six", "0.1.0")).length).toBeGreaterThan(0);
    new FolderRegistry(url).init(served);
    const source = "modules/acme.six/0.1.0/source.json";
    expect(json(`bazel/${source}`)["url"]).toBe(`${served}/dl/acme.six/0.1.0.tar.gz`);
    // What isn't served yet can still be proved.
    expect(new Client(url).forBazel(join(folder, "copy"))).toBe(`${url}/copy`);
    expect(json(`copy/${source}`)).toEqual({ ...json(`bazel/${source}`), url: `${url}/dl/acme.six/0.1.0.tar.gz` });
    expect(client.forBazel("unused")).toBe(`${served}/bazel`);
  } finally {
    await server.stop(true);
  }
});

test("what a publish is refused for", async () => {
  await expect(new Client(url).publish(archive("acme/six"))).rejects.toThrow("isn't a registry");
  const client = await filled();
  const [six, before] = [archive("acme/six", "0.1.0", { kind: "theory" }), readdirSync(folder, { recursive: true }).length];
  expect(await client.publish(six)).toEqual({ new: false });
  await expect(client.publish(archive("acme/six", "0.1.0", { kind: "theory" }, "y\n"))).rejects.toThrow("never changes");
  await expect(client.publish(archive("acme/six", "0.2.0"))).rejects.toThrow("can't change its kind");
  await expect(client.publish(archive("acme/a", "0.1.0", { theories: { "acme/six": "0.3.0" } }))).rejects.toThrow("acme/six 0.3.0, which isn't in");
  await expect(client.publish(archive("acme/a", "0.1.0", { theories: { "acme/fold": "0.1.0" } }))).rejects.toThrow("of kind library, not theory");
  await expect(client.publish(new Uint8Array([1]))).rejects.toThrow(".tar.gz");
  expect(readdirSync(folder, { recursive: true }).length).toBe(before);
});

test("a record changes the verdict, and a failed version isn't the latest", async () => {
  const client = await filled();
  const next = archive("acme/six", "0.1.1", { kind: "theory" });
  await client.publish(next);
  expect((await client.package("acme/six"))["latest"]).toBe("0.1.1");
  await expect(client.record("acme/six", "0.1.1", { archive_sha256: "0", verdict: "proved" })).rejects.toThrow("another archive");
  await client.record("acme/six", "0.1.1", { archive_sha256: sha256(next), verdict: "failed" });
  const info = await client.package("acme/six");
  expect([info["latest"], info.versions.map((v) => v["verdict"])]).toEqual(["0.1.0", ["failed", "pending"]]);
  expect(json("bazel/modules/acme.six/metadata.json")["versions"]).toEqual(["0.1.0", "0.1.1"]);
});

test("a folder with other files isn't made a registry", () => {
  writeFileSync(join(folder, "mine.txt"), "");
  expect(() => new FolderRegistry(url).init()).toThrow("has other files");
});
