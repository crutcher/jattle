#!/usr/bin/env python3
"""Plants one bug at a time in what `e` is, builds the driver without proofs, and shows which cases go wrong;
last, the *late* shape, where `Process` holds exceptions and each read makes a value.
`python3 docs/frontier/reviews/02/b4/plants.py [NAME]` from the repository's root, on a clean tree."""
import pathlib
import subprocess
import sys

EVAL = "crates/verne/eval/src/eval_ir.rt"
PROCESS = "crates/verne/eval/src/process.rt"
DRIVER = "docs/frontier/reviews/02/b1/driver/src/main.rt"
TARGET = "docs/frontier/reviews/02/b1/driver"
READ = "    let v = m.process.excs[n - 1].clone();\n"
MADE = "    let v = match reify(e, m.world, &m.process) {\n        Some(v) => v,"
COPY = """    let v = match m.process.excs[n - 1].clone() {
        Value::Ref(d, c, t) => {
            let fields = m.process.heap[c as usize].fields.clone();
            m.process.heap.push(Cell { decl: d, name: t.as_ref().clone(), fields });
            Value::Ref(d, (m.process.heap.len() - 1) as u32, t)
        }
        v => v,
    };
"""
THROWN = "    }\n    Exception::Raised(v)\n}\n\nfn is_throw"
PLANTS = {
    "each read makes a new object, so a stored field is lost at rethrow()": [(EVAL, READ, COPY)],
    "a mutable exception is thrown by value": [(EVAL, THROWN, """    }
    match crate::reflect::materialize_all(crate::reflect::PRINT_FUEL, &m.process.heap, &[], &vec![v.clone()]) {
        Some(ws) => Exception::Raised(ws[0].clone()),
        None => Exception::Raised(v),
    }
}

fn is_throw""")],
    "the depth limit gets a value": [
        (EVAL, "        Exception::StackOverflowError => false,\n        _ => true,", "        _ => true,"),
        (EVAL, "        Exception::DivideError => Some(instance(", "        Exception::StackOverflowError => Some(instance(STACKOVERFLOWERROR, b\"StackOverflowError\", Vec::new())),\n        Exception::DivideError => Some(instance(")],
    "the way back runs at throw": [(EVAL, THROWN, "    }\n    uncaught(Exception::Raised(v), &mut m.process, &None)\n}\n\nfn is_throw")],
    "rethrow(e) leaves the old exception below": [(EVAL, "m.process.excs.pop().is_none()", "m.process.excs.len() == 0")],
    "throw(e) takes the place of the old exception": [(EVAL, "    if again {\n", "    if again | (m.process.excs.len() > 0) {\n")],
    "rethrow(e) throws the exception being handled": [(EVAL, "    if again {\n", "    if again & (m.process.excs.len() > 0) {\n        return rethrow(m);\n    }\n    if again {\n")],
    "the value has the handler's world": [(EVAL, "reify(e, m.world,", "reify(e, m.frame.handlers[m.frame.handlers.len() - 1].world,")],
    "an uncaught value isn't turned back": [(EVAL, "            if *d == DIVIDEERROR {\n                return Exception::DivideError;", "            if *d == COUNT as u32 {\n                return Exception::DivideError;")],
    "an uncaught mutable struct isn't read from the heap": [(EVAL, "        Some(ws) => {\n            if ws.len() == 1 {", "        Some(ws) => {\n            if ws.len() == 2 {")],
    "LATE: each read makes the value": [
        (PROCESS, "    pub excs: Vec<Value>,", "    pub excs: Vec<Exception>,"),
        (EVAL, MADE, "    let v = match reify(e.clone(), m.world, &m.process) {\n        Some(_) => e,"),
        (EVAL, READ, "    let v = match reify(m.process.excs[n - 1].clone(), m.world, &m.process) {\n        Some(v) => v,\n        None => return Stepped::Fail(Exception::Unsupported),\n    };\n"),
        (EVAL, "        Some(v) => Exception::Raised(v),\n        None => Exception::ErrorException(b\"rethrow() not", "        Some(e) => e,\n        None => Exception::ErrorException(b\"rethrow() not"),
        (DRIVER, "fn type_name(v: &Value) -> Vec<u8> {\n    match v {", "fn type_name(e: &Exception) -> Vec<u8> {\n    let v = match e {\n        Exception::Raised(v) => v,\n        other => return other.type_name().to_vec(),\n    };\n    match v {")],
    "LATE, with the throw's world beside it (no case is expected to see this)": [
        (PROCESS, "    pub excs: Vec<Value>,", "    pub excs: Vec<(Exception, u64)>,"),
        (EVAL, MADE, "    let v = match reify(e.clone(), m.world, &m.process) {\n        Some(_) => (e, m.world),"),
        (EVAL, READ, "    let (e, w) = (m.process.excs[n - 1].0.clone(), m.process.excs[n - 1].1);\n    let v = match reify(e, w, &m.process) {\n        Some(v) => v,\n        None => return Stepped::Fail(Exception::Unsupported),\n    };\n"),
        (EVAL, "        Some(v) => Exception::Raised(v),\n        None => Exception::ErrorException(b\"rethrow() not", "        Some((e, _)) => e,\n        None => Exception::ErrorException(b\"rethrow() not"),
        (DRIVER, "fn type_name(v: &Value) -> Vec<u8> {\n    match v {", "fn type_name(e: &(Exception, u64)) -> Vec<u8> {\n    let v = match &e.0 {\n        Exception::Raised(v) => v,\n        other => return other.type_name().to_vec(),\n    };\n    match v {"),
        (DRIVER, "        if a.1.excs[i] != b.1.excs[i] {", "        if (a.1.excs[i].0 != b.1.excs[i].0) | (a.1.excs[i].1 != b.1.excs[i].1) {")],
}

files = {f: pathlib.Path(f).read_text() for f in (EVAL, PROCESS, DRIVER)}
missed = 0
try:
    for name, edits in PLANTS.items():
        if len(sys.argv) > 1 and sys.argv[1] not in name:
            continue
        texts = dict(files)
        for f, old, new in edits:
            assert texts[f].count(old) == 1, (name, old, texts[f].count(old))
            texts[f] = texts[f].replace(old, new)
        for f, t in texts.items():
            if pathlib.Path(f).read_text() != t:
                pathlib.Path(f).write_text(t)
        built = subprocess.run(["nice", "-n", "19", "bazel", "build", f"//{TARGET}:handlers_unproved"], capture_output=True, text=True)
        if built.returncode:
            print(f"{name}: doesn't build\n" + "\n".join(l for l in built.stderr.splitlines() if "error" in l)[:900])
            missed += 1
            continue
        try:
            ran = subprocess.run([f"bazel-bin/{TARGET}/handlers_unproved"], capture_output=True, text=True, timeout=30)
            wrong = list(dict.fromkeys(line[6:] for line in ran.stdout.splitlines() if line.startswith("WRONG")))
            print(f"{name}: {'NOT SEEN' if ran.returncode == 0 else '; '.join(wrong) or f'exit {ran.returncode}'}", flush=True)
            missed += (ran.returncode == 0) != ("no case is expected" in name)
            if name.startswith("LATE"):
                print("\n".join(l for l in ran.stdout.splitlines() if l.startswith("  recursion"))[:900])
        except subprocess.TimeoutExpired:
            print(f"{name}: never ends")
finally:
    for f, t in files.items():
        pathlib.Path(f).write_text(t)
sys.exit(missed)
