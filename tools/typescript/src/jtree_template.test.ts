// Tests of lib/jtree.ts's templates (#1989; ported from tools/python/jtree_test.py's TemplateTest, #749).
import { expect, test } from "bun:test";
import { atom, Leaf, Node, oneLine, PrintError, source, template, TemplateError, type Tree } from "../lib/jtree.ts";
import { PyRandom } from "../lib/pyrandom.ts";
import { Gen } from "./jtree_check.ts";

test("a template reads as the tree it writes", () => {
  const t = template('(call-i x + (call f 1 -2 -0.0 5.0e-5 true "a (b" ::))').fill() as Node;
  const leaves: [string, string][] = [["1", "Integer"], ["-2", "Integer"], ["-0.0", "Float"], ["5.0e-5", "Float"], ["true", "Bool"], ['"a (b"', "String"], ["::", "Identifier"]];
  expect(t.children[0]).toEqual(new Leaf("x", "Identifier"));
  expect(t.children[2]).toEqual(new Node("call", [new Leaf("f", "Identifier"), ...leaves.map(([x, k]) => new Leaf(x, k))]));
});

test("random trees read back", () => {
  // JuliaSyntax's one-line form, kinds and all, is a template with no holes. The trees are jtree_check.ts's
  // (its generator, seed 1).
  const gen = new Gen(new PyRandom(1n));
  for (let i = 0; i < 300; i++) {
    const line = oneLine(gen.program());
    const t = template(line).fill();
    expect(oneLine(t)).toBe(line);
    // And with the kinds left out, which the spelling gives.
    const bare = line.replace(/::(Identifier|Integer|Float|Bool)(?=[ )])/g, "");
    expect(template(bare).fill()).toEqual(t);
  }
});

test("holes by name", () => {
  const t = template("(call-i ?a ?op ?b)");
  expect(oneLine(t.fill(null, { a: "x", op: "+", b: atom("1") }))).toBe("(call-i x::Identifier +::Identifier 1::Integer)");
  expect(template("(call-i ?a ?op ?b)")).toBe(t); // read once
  expect(t.holes.map((h) => h.name)).toEqual(["a", "op", "b"]);
  expect(template("?a:x").fill(null, { a: "y" })).toEqual(new Leaf("y", "Identifier"));
});

test("the heads that look like holes", () => {
  const t = template("(? ?c (... ?a) b)").fill(null, { c: "x", a: "y" }) as Node;
  expect([t.head, (t.children[1] as Node).head]).toEqual(["?", "..."]);
});

test("sorts are made from left to right", () => {
  const seen: string[] = [];
  const make = (sort: string) => {
    seen.push(sort);
    return `${sort.toLowerCase()}${seen.length}`;
  };
  const t = template("(? (call-i ?a:Int < ?b:Int) ?c:Bool ?d:Int)").fill(make, { b: "z" });
  expect(seen).toEqual(["Int", "Bool", "Int"]);
  expect(source(t)).toBe("int1 < z ? bool2 : int3");
});

test("a name twice is one tree", () => {
  const made = ["x", "y", "z"][Symbol.iterator]();
  const t = template("(= ?k:name (call-i ?k:name + ?a:name))").fill(() => made.next().value as string);
  expect(source(t)).toBe("x = x + y");
});

test("holes for many", () => {
  const t = template("(call f ?args... (parameters ?kw...))");
  expect(source(t.fill(null, { args: ["a", atom("1")], kw: [] }))).toBe("f(a, 1; )");
  expect(source(template("(block-p a ?rest:stmts...)").fill(() => ["b", "c"]))).toBe("(a; b; c)");
});

test("a hole left or filled wrongly is refused", () => {
  const refused = (f: () => Tree, message: RegExp) => expect(f).toThrow(message);
  refused(() => template("(call-i ?a + ?b)").fill(null, { a: "x" }), /nothing fills `\?b`/);
  refused(() => template("(call-i ?a + ?b)").fill(() => "x", { a: "x" }), /nothing fills `\?b`/); // no sort, so nothing to ask for
  refused(() => template("(call-i ?a + ?b)").fill(null, { a: "x", b: "y", c: "z" }), /no hole `\?c`/);
  refused(() => template("(call f ?a)").fill(null, { a: ["x"] }), /takes a tree/);
  refused(() => template("(call f ?a)").fill(null, { a: null as unknown as string }), /takes a tree/);
  refused(() => template("(call f ?a...)").fill(null, { a: "xy" }), /takes a list/);
});

test("a template that can't be read", () => {
  for (const text of ["", "(call f", "(call f))", "()", "((call f))", "a b", "(f ?A)", "(f ?a:b:c)", "?a...", "(f ?a ?a:Int)", "(f ?a ?a...)", "(f 0x10)", "(f 1e3)", "(f a::Int)", "(f ::Identifier)", '(f "a)']) {
    expect(() => template(text), text).toThrow(TemplateError);
  }
});

// The printer's forms that jtree.py gained after the port (#2507): jtree_test.py's SourceTest cases for
// them, each tree a template with no holes, as its `prints` and `refuses` take them.
const prints = (...cases: [string, string][]) => {
  for (const [text, want] of cases) expect(source(template(text).fill()), text).toBe(want);
};
const refuses = (...cases: string[]) => {
  for (const text of cases) expect(() => source(template(text).fill()), text).toThrow(PrintError);
};

test("docstrings", () => {
  // A docstring is on the line before what it documents, at the top level and in a block (#2076):
  // JuliaSyntax's tree for `"Doc."` then `f(x) = 1` is the first.
  prints(
    ['(toplevel (doc (string "Doc.") (function-= (call f x) 1)) (call println (call f 1)))', '"Doc."\nf(x) = 1\nprintln(f(1))\n'],
    ['(block (doc (string "D") (= x 1)))', 'begin\n    "D"\n    x = 1\nend'],
  );
  refuses('(doc (string "D"))');
});

test("docstrings and macro calls in other places", () => {
  // Only a line of the top level or of a `begin` is documented.
  refuses('(if a (block (doc (string "D") x)))', '(call f (doc (string "D") x))');
  // A macro call takes all that follows it, and spaces part its arguments.
  prints(
    ["(call-i (macrocall (macro_name m) a) + b)", "(@m a) + b"],
    ["(vect (macrocall (macro_name m) a) b)", "[(@m a), b]"],
    ["(macrocall (macro_name m) a +)", "@m a (+)"],
    ["(macrocall (macro_name m) (macrocall (macro_name m)) b)", "@m (@m) b"],
    ["(macrocall (macro_name m) (call-i a + b) (::-pre T))", "@m (a + b) (::T)"],
  );
  // A bare tuple would take the next argument, only a call has a macro's name, and `outer ::T` is a
  // declaration of `outer`.
  refuses("(macrocall (macro_name m) (tuple a b) c)", "(macro_name m)", "(macrocall x a)", "(for (iteration (in (outer (::-pre T)) x)) (block))");
});

test("macro calls", () => {
  // Macro calls as JuliaSyntax reads them (#2077): arguments after spaces, or in brackets right after the
  // name, and a name qualified by a module.
  prints(
    ["(macrocall (macro_name inline) (function-= (call f x) 1))", "@inline f(x) = 1"],
    ["(macrocall (. Base (macro_name propagate_inbounds)) (function-= (call f x) 1))", "Base.@propagate_inbounds f(x) = 1"],
    ["(function-= (call f (macrocall-p (macro_name nospecialize) x) y) 1)", "f(@nospecialize(x), y) = 1"],
    ["(function (call f x) (block (macrocall (macro_name inline)) x))", "function f(x)\n    @inline\n    x\nend"],
    ["(macrocall (macro_name noinline) (function (call f x) (block x)))", "@noinline function f(x)\n    x\nend"],
  );
});

test("unnamed parameters", () => {
  // Unnamed parameters as JuliaSyntax reads them (#2078), alone and taking the rest.
  prints(
    ["(function-= (call f (::-pre Int) (... (::-pre Bool))) 1)", "f(::Int, ::Bool...) = 1"],
    ["(function-= (call f x (::-pre (curly Union Int Bool))) x)", "f(x, ::Union{Int, Bool}) = x"],
  );
});
