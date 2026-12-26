// Tests of tools/typescript/src/law_fixtures.ts (#843): what it takes for a header, and what it lets pass.
// Ported from napes's tools/python/law_fixtures_test.py (#1035), with the layout renamed to fixtures/.
import { describe, expect, test } from "bun:test";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { anttBinary, anttLib } from "../lib/antt.ts";
import { crateDir } from "../lib/crate_dirs.ts";
import { type Declaration, HeaderError, judge, type Module, parseHeader, type Report, run } from "./law_fixtures.ts";

const REJECT = "-- expect: reject [TypeMismatch] claim\n-- why: it is false\n";

const error = (kind: string, message = "no") => ({ kind, message });

function declaration(name: string, ...errors: { kind: string; message: string }[]): Declaration {
  return { name, status: "rejected", errors, obligations: [] };
}
const withStatus = (name: string, status: string): Declaration => ({ name, status, errors: [], obligations: [] });

function module(declarations: Declaration[] = [], { admitted = 1, outside = 0, stopped = null as Module["stopped"] } = {}): Module {
  return {
    declaration_reports: declarations,
    counts: { admitted, errors_outside: outside },
    stopped,
    verdict: declarations.length || outside || stopped ? "rejected:user" : "accepted",
  };
}

describe("the header", () => {
  const refused = (text: string, words: string) => {
    expect(() => parseHeader(text)).toThrow(HeaderError);
    expect(() => parseHeader(text)).toThrow(words);
  };

  test("reads every line", () => {
    const header = parseHeader(
      "-- expect: reject [TypeMismatch] claim\n-- also: [DependsOnUnadmitted] user\n-- message: expected `a`\n-- why: the first line\n-- and the second.\nfrom M use a\n-- not this\n",
    );
    expect([...header.refused]).toEqual([
      ["claim", "TypeMismatch"],
      ["user", "DependsOnUnadmitted"],
    ]);
    expect(header.messages).toEqual(["expected `a`"]);
    expect(header.why).toBe("the first line and the second.");
  });

  test("a reason is required", () => {
    refused("-- expect: reject [TypeMismatch] claim\nclaim : A\n", "`-- why:`");
    refused("-- expect: reject [TypeMismatch] claim\n-- it is false\n", "`-- why:`");
    refused("-- expect: reject [TypeMismatch] claim\n-- why:\nclaim : A\n", "no reason");
    refused("-- expect: accept\n", "`-- why:`");
    refused("-- expect: accept", "no reason");
  });

  test("the first line", () => {
    refused("claim : A\n", "line 1");
    refused("-- expect: reject [TypeMismatch]\n-- why: x\n", "line 1");
    refused("-- expect: reject claim\n-- why: x\n", "line 1");
  });

  test("a limit refuses no claim", () => {
    refused("-- expect: reject [ResourceLimit] claim\n-- why: x\n", "doesn't refuse a claim");
    refused(REJECT.replace("-- why", "-- also: [HasHoles] b\n-- why"), "doesn't refuse a claim");
  });

  test("a mistake in the text refuses no claim", () => {
    for (const kind of ["Parse", "Layout", "NoModule", "Scope", "Unsupported", "NotYetSupported"]) {
      refused(`-- expect: reject [${kind}] claim\n-- why: x\n`, `[${kind}] doesn't refuse a claim`);
      refused(REJECT.replace("-- why", `-- also: [${kind}] b\n-- why`), `[${kind}] doesn't refuse a claim`);
    }
  });

  test("misplaced lines", () => {
    refused("-- expect: accept\n-- also: [Scope] a\n-- why: x\n", "only for a reject");
    refused(REJECT.replace("-- why", "-- also: b\n-- why"), "`-- also: [Kind] name`");
    refused(REJECT.replace("-- why", "-- also: [Unsolved] claim\n-- why"), "twice");
  });
});

describe("the judgement", () => {
  const wrong = (header: string, entry: Module, words: string) => {
    const told = judge(parseHeader(header), entry);
    expect(told.length).toBe(1);
    expect(told[0]).toContain(words);
  };

  test("as the header says", () => {
    expect(judge(parseHeader(REJECT), module([declaration("claim", error("TypeMismatch"), error("Scope"))]))).toEqual([]);
  });

  test("a claim that becomes provable fails", () => {
    wrong(REJECT, module(), "`claim` should be refused with [TypeMismatch], and was admitted");
  });

  test("a claim refused for another reason fails", () => {
    wrong(REJECT, module([declaration("claim", error("Scope"))]), "was with [Scope]");
    wrong(REJECT, module([withStatus("claim", "unsolved")]), "was with [Unsolved]");
  });

  test("unsolved", () => {
    const header = parseHeader(REJECT.replace("TypeMismatch", "Unsolved"));
    expect(judge(header, module([withStatus("claim", "unsolved")]))).toEqual([]);
  });

  test("a refusal that the header leaves out", () => {
    const claim = declaration("claim", error("TypeMismatch"));
    wrong(REJECT, module([claim, declaration("helper", error("Scope"))]), "`helper` was refused with [Scope]");
    wrong(REJECT, module([claim, withStatus("helper", "has-holes")]), "`helper` was refused with [HasHoles]");
  });

  test("an error outside the claims", () => {
    const claim = declaration("claim", error("TypeMismatch"));
    wrong(REJECT, module([claim], { outside: 1 }), "outside any declaration");
    wrong(REJECT, module([claim, declaration("", error("Scope", "no `Lenz`"))], { outside: 1 }), "declaration: [Scope] no `Lenz`");
    wrong(REJECT, module([], { stopped: error("Parse") }), "judged no claim: [Parse]");
  });

  test("messages: a claim refused with other words fails", () => {
    const header = REJECT.replace("-- why", "-- message: found `b`\n-- why");
    expect(judge(parseHeader(header), module([declaration("claim", error("TypeMismatch", "found\n  `b`, not `a`"))]))).toEqual([]);
    wrong(header, module([declaration("claim", error("TypeMismatch", "found `c`"))]), "no error of `claim` says");
  });

  test("accept", () => {
    const header = "-- expect: accept\n-- why: x\n";
    expect(judge(parseHeader(header), module())).toEqual([]);
    wrong(header, module([], { admitted: 0 }), "declares nothing");
    wrong(header, module([declaration("use", error("Scope"))]), "`use` was refused with [Scope]");
    wrong(header, { ...module(), verdict: "accepted:with-axioms" }, "accepted:with-axioms");
  });
});

describe("a run, with a stand-in for AnTT", () => {
  const setUp = () => {
    const crate = mkdtempSync(join(tmpdir(), "law_fixtures-test-"));
    for (const name of ["specs", "lemmas", "fixtures/accept", "fixtures/reject"]) mkdirSync(join(crate, name), { recursive: true });
    writeFileSync(join(crate, "specs", "Lemmas.antt"), "pub mod A\n");
    const put = (name: string, text: string) => {
      const path = join(crate, "fixtures", `${name}.antt`);
      mkdirSync(join(path, ".."), { recursive: true });
      writeFileSync(path, text);
    };
    put("reject/False", REJECT);
    const modules: Module[] = [{ ...module([declaration("claim", error("TypeMismatch"))]), name: "laws.reject.False", library: "laws" }];
    const errors = (mods: Module[] = modules) => {
      const lines: string[] = [];
      const checker = (): Report => ({ modules: mods, caught: [] });
      const count = run("antt", "lib", "x", crate, { out: (l) => lines.push(l), checker });
      const errs = lines.filter((l) => l.startsWith("error: "));
      expect(errs.length).toBe(count);
      return errs.join("\n");
    };
    return { crate, put, modules, errors, done: () => rmSync(crate, { recursive: true, force: true }) };
  };

  test("passes", () => {
    const t = setUp();
    expect(t.errors()).toBe("");
    t.done();
  });

  test("a file that AnTT did not check", () => {
    const t = setUp();
    expect(t.errors([])).toContain("didn't check it");
    t.done();
  });

  test("a file out of place", () => {
    const t = setUp();
    t.put("rejects/False", REJECT);
    expect(t.errors()).toContain("a fixture is fixtures/accept");
    t.done();
  });

  test("the folder and the header disagree", () => {
    const t = setUp();
    t.put("accept/False", REJECT);
    expect(t.errors()).toContain("the header says reject, and the file is in fixtures/accept");
    t.done();
  });

  test("no fixture", () => {
    const t = setUp();
    unlinkSync(join(t.crate, "fixtures", "reject", "False.antt"));
    expect(t.errors()).toContain("has no fixture");
    t.done();
  });

  test("a lemma that is refused", () => {
    const t = setUp();
    t.modules.push({ ...module([], { outside: 1 }), name: "Rattle.x.specs.Lemmas.A", library: "Rattle" });
    expect(t.errors()).toContain("isn't accepted by AnTT alone");
    t.done();
  });
});

// With the real AnTT, where Rattle's bootstrap built it: facts' fixtures pass, and a copy of them in which a
// refused claim was made true, and another claim refused for another reason, fails on both.
describe.skipIf(!existsSync(anttBinary()))("facts' fixtures, with AnTT", () => {
  test("pass as they are, and fail when a claim becomes provable or is refused for another reason", () => {
    const facts = crateDir("facts");
    const quiet = () => {};
    expect(run(anttBinary(), anttLib(), "facts", facts, { out: quiet })).toBe(0);
    const copy = mkdtempSync(join(tmpdir(), "law_fixtures-facts-"));
    try {
      cpSync(facts, copy, { recursive: true });
      const edit = (name: string, from: string, to: string) => {
        const path = join(copy, "fixtures", "reject", `${name}.antt`);
        const text = readFileSync(path, "utf8");
        expect(text).toContain(from);
        writeFileSync(path, text.replace(from, to));
      };
      // The state after a stop is the one written: now true, so provable.
      edit("StateStopRollsBack", "≡ (stop e, s)\n", "≡ (stop e, t)\n");
      // A misspelled import: refused, but by scope, not by the claim's falsehood.
      edit("PlainStateReadsTheOldState", "Zoo use MonadCore\n", "Zoo use MonadCor\n");
      const lines: string[] = [];
      run(anttBinary(), anttLib(), "facts", copy, { out: (l) => lines.push(l) });
      const errors = lines.filter((l) => l.startsWith("error: ")).join("\n");
      expect(errors).toContain("StateStopRollsBack.antt: `put-throw` should be refused with [TypeMismatch], and was admitted");
      expect(errors).toContain("PlainStateReadsTheOldState.antt: `modify-get` should be refused with [TypeMismatch], and was with [Scope]");
    } finally {
      rmSync(copy, { recursive: true, force: true });
    }
  }, 120_000); // AnTT checks every fixture: past bun's 5 s default on a loaded machine (B52's precheck)
});
