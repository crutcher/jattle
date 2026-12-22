#!/bin/bash
# Checks crates/lexer's and crates/syntax's specs and lemmas with AnTT alone, without the Rattle compiler.
#
#   tools/spec_check.sh [--no-cache] [--allow-holes]      (SPEC_PROJECT=DIR sets up DIR in place of build/specdev)
#
# It copies them into a standalone AnTT project under build/specdev, with a stand-in for the types
# that Rattle generates from each crate (`Rattle.lexer.types`, `Rattle.syntax.types`): a data type for
# each `pub enum`, a record for each `pub struct`, and the constant tables of each file. The lemmas about
# lists that they import from Rattle's core library are copied from the Rattle checkout.
# The Bazel build is the verdict, and this is only a faster loop.

set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
rattle=${RATTLE:-$root/../rattle}
antt=$rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt
project=${SPEC_PROJECT:-$root/build/specdev}

rm -rf "$project/src"
mkdir -p "$project/src/lexer" "$project/src/syntax"
cat > "$project/antt-project.json" <<JSON
{"name": "Rattle", "mounts": {"std": "$rattle/antt/lib", "native": "$rattle/antt/lib/native", "text": "$rattle/antt/lib/native-text"}, "native-extensions": ["nat", "char", "string"]}
JSON
printf 'pub mod core\npub mod lexer\npub mod syntax\npub mod Try\n' > "$project/src/Lib.antt"

# `Rattle.core.specs.Lemmas.Unsafe.Elements`, which the lexer's lemmas import (#235). What it imports
# from the core library in turn needs Rattle's logic, so the two definitions that it uses are stated here.
core=$project/src/core/specs
mkdir -p "$core/Lemmas/Unsafe" "$core/Sequences" "$core/Traits"
echo 'pub mod specs' > "$project/src/core.antt"
printf 'pub mod Lemmas\npub mod Sequences\npub mod Traits\n' > "$core.antt"
echo 'pub mod Unsafe' > "$core/Lemmas.antt"
echo 'pub mod Elements' > "$core/Lemmas/Unsafe.antt"
echo 'pub mod Array' > "$core/Sequences.antt"
echo 'pub mod Cmp' > "$core/Traits.antt"
echo '-- Made by tools/spec_check.sh: the lexer imports this module, and uses nothing from it.' > "$core/Traits/Cmp.antt"
cp "$rattle/rattle/library/core/specs/Lemmas/Unsafe/Elements.antt" "$core/Lemmas/Unsafe/Elements.antt"
cat > "$core/Sequences/Array.antt" <<'ANTT'
-- Made by tools/spec_check.sh: `Each` and `Steps`, as Rattle's core library defines them.
from std.List use List, [], ◌∷◌
from std.Logic use Lift

abbrev pub Each {κ} : {A : Type 0} → (A → Type κ) → List A → Type κ
Each _ [] = Unit
Each Holds (first ∷ rest) = Holds first × Each Holds rest

mod _ {ℓ} {State Item Result : Type 0} where
  abbrev pub Steps :
      (gives : State → Item → Result → State → Type ℓ) → State → List Item → List Result → Type ℓ
  Steps _ _ [] [] = Unit {ℓ}
  Steps gives state (item ∷ items) (result ∷ results) =
      (next : State) × gives state item result next × Steps gives next items results
  Steps _ _ _ _ = Lift {0, ℓ} ⊥
ANTT
[ -f "$project/Try.antt" ] && cp "$project/Try.antt" "$project/src/Try.antt" || echo '-- Texts to evaluate go here.' > "$project/src/Try.antt"
# Each crate's types, the lexer's first: the parser's may name them.
python3 - "$root" "$project/src" <<'PY'
import contextlib, pathlib, re, sys
root, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
outside = {}
# The types of these crates, and of `nat`, which `syntax` uses, that a contract sees as their models. As in
# Rattle, a type that holds one takes the type of its model as a parameter: `literal-Value IntLiteral Scaled`.
models = {name for crate in ("lexer", "nat", "syntax") for file in (root / "crates" / crate / "src").rglob("*.rt")
          for name in re.findall(r"^impl Model for (\w+)", file.read_text(), re.M)}
for crate in ("lexer", "syntax"):
  with open(out / crate / "types.antt", "w") as f, contextlib.redirect_stdout(f):
    src = root / "crates" / crate / "src"
    print("-- Made by tools/spec_check.sh from the crate's source, as Rattle would make it.")
    print("from Prim.Native.Nat use ℕ")
    print("from std.Bool use Bool")
    print("from std.List use List, [], ◌∷◌")
    # Enums are data types and structs are records, each named after its module, in an order in which
    # each comes after the types that it names.
    types = {"bool": "Bool", "u8": "ℕ", "u16": "ℕ", "u32": "ℕ", "u64": "ℕ", "usize": "ℕ", "Vec<u8>": "List ℕ"}
    if outside:
        print("from Rattle.lexer.types use " + ", ".join(sorted(set(outside.values()))))
        types.update(outside)
    items = []
    for file in sorted(src.glob("*.rt")):
        text = file.read_text()
        for name, variants in re.findall(r"^pub enum (\w+) \{(.*?)^\}", text, re.S | re.M):
            cases = [(c, p) for c, p in re.findall(r"^\s*(\w+)(?:\(([\w, ]+)\))?,", variants, re.M)]
            items.append(("data", f"{file.stem}-{name}", name, cases))
        for name, fields in re.findall(r"^pub struct (\w+) \{(.*?)^\}", text, re.S | re.M):
            items.append(("record", f"{file.stem}-{name}", name, re.findall(r"^\s*pub (\w+): ([\w<>]+),", fields, re.M)))
    local = {**outside, **{short: full for _, full, short, _ in items}}
    if crate == "lexer":
        outside = {short: full for _, full, short, _ in items}
    done = set(types) | models
    for name in models:
        types[name] = f"{name}-model"
    while items:
        for item in items:
            kind, full, short, parts = item
            named = [re.sub(r"^Vec<(.*)>$", r"\1", x.strip()) for _, t in parts if t for x in t.split(",")]
            if set(named) <= done | {""}:
                held = dict.fromkeys(types[x] for x in named if x in models)   # in order, each one once
                taking = f" ({' '.join(held)} : Type 0)" if held else ""
                if kind == "data":
                    print(f"pub data {full}{taking} : Type 0 where")
                    for case, payload in parts:
                        args = "".join((types.get(x.strip()) or local[x.strip()]) + " → " for x in payload.split(",")) if payload else ""
                        print(f"  {case} : {args}{' '.join([full, *held])}")
                else:
                    print(f"pub record {full}{taking} : Type 0 where")
                    for field, ty in parts:
                        inner = re.fullmatch(r"Vec<(.*)>", ty)
                        name = types.get(ty) or (("List " + (types.get(inner.group(1)) or local[inner.group(1)])) if inner else local[ty])
                        print(f"  pub {field} : {name}")
                done.add(short)
                if short not in models:
                    types[short] = full
                items.remove(item)
                break
        else:
            raise SystemExit(f"can't order the types: {[i[1] for i in items]}")
    for file in sorted(src.glob("*.rt")):
        for name, items in re.findall(r"^pub const (\w+): \[u32; \d+\] = \[(.*?)\];", file.read_text(), re.S | re.M):
            numbers = ", ".join(re.findall(r"(?<![/\w])\d+", re.sub(r"//.*", "", items)))
            print(f"abbrev pub {file.stem}-{name} : List ℕ")
            print(f"{file.stem}-{name} = [ {numbers} ]")
PY
for crate in lexer syntax; do
  printf 'pub mod types\npub mod specs\n' > "$project/src/$crate.antt"
  cp -r "$root/crates/$crate/specs" "$project/src/$crate/specs"
  mv "$project/src/$crate/specs/Lib.antt" "$project/src/$crate/specs.antt"
  # Rattle finds this file by its name, so no `mod` line lists it. AnTT alone needs one.
  [ ! -f "$project/src/$crate/specs/Impls.antt" ] || echo 'pub mod Impls' >> "$project/src/$crate/specs.antt"
  cp -r "$root/crates/$crate/lemmas" "$project/src/$crate/specs/Lemmas"
done

cd "$project"
status=0
ANTT_CACHE_DIR=$project/cache "$antt" check "$@" src 2>&1 | sed -E "s#src/(core|lexer|syntax)/#\1/#g" || status=${PIPESTATUS[0]}
echo "exit $status"
exit "$status"
