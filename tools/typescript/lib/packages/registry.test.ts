import { afterAll, beforeAll, describe, expect, test } from "bun:test";
import { Client, ClientError, defaultVersion, dependenciesOf, splitSpec, type PackageInfo } from "./registry.ts";

let answer: (path: string) => Response = () => Response.json({});
const seen: { path: string; method: string; authorization: string | null }[] = [];
let server: ReturnType<typeof Bun.serve>;
let url = "";

beforeAll(() => {
  server = Bun.serve({
    port: 0,
    hostname: "127.0.0.1",
    fetch(request) {
      const { pathname, search } = new URL(request.url);
      seen.push({ path: pathname + search, method: request.method, authorization: request.headers.get("Authorization") });
      return answer(pathname);
    },
  });
  url = `http://127.0.0.1:${server.port}`;
});
afterAll(() => void server.stop(true));

async function refusal(work: () => Promise<unknown>): Promise<ClientError> {
  try {
    await work();
  } catch (e) {
    if (e instanceof ClientError) return e;
    throw e;
  }
  throw new Error("nothing was refused");
}

describe("answers that are refused, in one line", () => {
  const cases: [string, () => Response, string][] = [
    ["a failure", () => new Response("<html>", { status: 500 }), "the registry answered 500: Internal Server Error"],
    ["an error of two lines", () => Response.json({ error: "two\nlines" }, { status: 404 }), "the registry answered 404: two lines"],
    ["a list", () => new Response("[1]"), "isn't a JSON object"],
    ["no versions", () => Response.json({}), "has no list of versions"],
    ["a bad version", () => Response.json({ versions: [{ version: "one" }] }), "isn't a version like 1.2.3"],
    ["a redirect", () => new Response(null, { status: 302, headers: { Location: "http://127.0.0.1:1/x" } }), "answered 302"],
  ];
  test.each(cases)("%s", async (_, reply, message) => {
    answer = reply;
    const error = await refusal(() => new Client(url).package("acme/thing"));
    expect(error.message).toContain(message);
    expect(error.message).not.toContain("\n");
  });
});

test("only a request with a body carries the token", async () => {
  answer = () => Response.json({ packages: [] });
  seen.length = 0;
  const client = new Client(url + "/", "secret");
  await client.packages("a b");
  await client.publish(new Uint8Array([1]));
  await client.record("acme/thing", "0.1.0", {});
  expect(seen.map((s) => [s.method, s.path, s.authorization])).toEqual([
    ["GET", "/api/v1/packages?q=a+b", null],
    ["POST", "/api/v1/publish", "Bearer secret"],
    ["POST", "/api/v1/packages/acme/thing/0.1.0/record", "Bearer secret"],
  ]);
});

test("a proxy is never used for a registry on this machine", async () => {
  const script = `import { Client } from ${JSON.stringify(`${import.meta.dir}/registry.ts`)};
    console.log(JSON.stringify(await new Client(process.argv[1]!, "secret").publish(new Uint8Array([1]))));`;
  answer = () => Response.json({ ok: true });
  const child = Bun.spawn([process.execPath, "-e", script, url], {
    env: { PATH: process.env["PATH"] ?? "", HTTP_PROXY: "http://127.0.0.1:1", http_proxy: "http://127.0.0.1:1" },
    stdout: "pipe",
    stderr: "pipe",
  });
  expect(await new Response(child.stdout).text()).toContain('{"ok":true}');
});

test("bad URLs, tokens and names", async () => {
  expect(() => new Client("file://host/etc")).toThrow("registry URL");
  expect(() => new Client(url, "bad token\nsecond")).toThrow("the token has spaces");
  expect(() => splitSpec("../../x")).toThrow("isn't a package name");
  expect(() => splitSpec("acme/thing@one")).toThrow("isn't a version");
  expect(splitSpec("acme/thing@1.2.3")).toEqual(["acme/thing", "1.2.3"]);
  expect((await refusal(() => new Client("http://127.0.0.1:1").packages())).message).toContain("can't reach");
});

test("the default version, and dependencies in either form", () => {
  const info: PackageInfo = {
    latest: "0.2.0",
    versions: [{ version: "0.3.0-rc", yanked: "" }, { version: "0.2.0", yanked: "bad" }, { version: "0.1.0" }],
  };
  expect(defaultVersion(info, "acme/thing")).toBe("0.1.0");
  expect(() => defaultVersion({ versions: [{ version: "0.1.0", yanked: "bad" }] }, "acme/thing")).toThrow("is yanked");
  const listed = { dependencies: [{ name: "a/b", version: "0.1.0" }], test_dependencies: { "a/c": "0.2.0" } };
  expect([...dependenciesOf(listed)]).toEqual([["a/b", "0.1.0"], ["a/c", "0.2.0"]]);
  expect(() => dependenciesOf({ dependencies: 3 })).toThrow("aren't a table");
});

/** Serves versions, as "a/b@1.0.0" to what that one needs. */
function serve(versions: Record<string, Record<string, unknown>>): void {
  answer = (path) => {
    const name = path.replace("/api/v1/packages/", "");
    const found = Object.entries(versions).filter(([key]) => key.startsWith(`${name}@`));
    return Response.json({ versions: found.map(([key, more]) => ({ version: key.split("@")[1], ...more })) });
  };
}
const resolved = async (roots: [string, string][]) => Object.fromEntries(await new Client(url).resolve(new Map(roots)));

test("resolve: the greatest version wins, and what only a loser needed is left out", async () => {
  serve({
    "a/x@1.0.0": { dependencies: { "a/only": "1.0.0" } },
    "a/x@1.2.0": { theories: { "a/t": "1.0.0" } },
    "a/y@1.0.0": { dependencies: { "a/x": "1.2.0" }, test_dependencies: { "a/z": "1.0.0" } },
    "a/only@1.0.0": {},
    "a/t@1.0.0": {},
    "a/z@1.0.0": {},
  });
  const expected = { "a/x": "1.2.0", "a/y": "1.0.0", "a/t": "1.0.0", "a/z": "1.0.0" };
  expect(await resolved([["a/x", "1.0.0"], ["a/y", "1.0.0"]])).toEqual(expected);
  expect(await resolved([["a/y", "1.0.0"], ["a/x", "1.0.0"]])).toEqual(expected);
});

// Bazel takes the greatest version that any version asks for, one that lost too (only unreachable modules are
// dropped afterwards). `resolve` skips what a version asks for if a greater one of it was seen first, so what it
// gives depends on the order of the roots.
test("resolve: the order of the roots changes nothing", async () => {
  serve({
    "a/b@1.0.0": { theories: { "a/x": "1.0.0" } },
    "a/d@1.0.0": { theories: { "a/x": "1.1.0" } },
    "a/x@1.0.0": { theories: { "a/c": "2.0.0" } },
    "a/x@1.1.0": { theories: { "a/c": "1.0.0" } },
    "a/c@1.0.0": {},
    "a/c@2.0.0": {},
  });
  const one = await resolved([["a/b", "1.0.0"], ["a/d", "1.0.0"]]);
  expect(await resolved([["a/d", "1.0.0"], ["a/b", "1.0.0"]])).toEqual(one);
  expect(one["a/c"]).toBe("2.0.0");
});
