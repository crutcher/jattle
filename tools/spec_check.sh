#!/bin/bash
# Checks crates/syntax's specs and lemmas with AnTT alone, without the Rattle compiler.
#
#   tools/spec_check.sh [--no-cache] [--allow-holes]
#
# It copies them into a standalone AnTT project under build/specdev, with a stand-in for the types
# that Rattle generates from the crate (`Rattle.syntax.types`), made from `enum Kind` in
# src/token.rt, with `struct Token` as a record of its fields, and the constants of src/unicode.rt. The Bazel build is the verdict, and this is only a faster loop.

set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
rattle=${RATTLE:-$root/../rattle}
antt=$rattle/rattle/build/cargo/x86_64-unknown-linux-musl/release/antt
project=$root/build/specdev
crate=$root/crates/syntax

rm -rf "$project/src"
mkdir -p "$project/src/syntax"
cat > "$project/antt-project.json" <<JSON
{"name": "Rattle", "mounts": {"std": "$rattle/antt/lib", "native": "$rattle/antt/lib/native", "text": "$rattle/antt/lib/native-text"}, "native-extensions": ["nat", "char", "string"]}
JSON
printf 'pub mod syntax\npub mod Try\n' > "$project/src/Lib.antt"
[ -f "$project/Try.antt" ] && cp "$project/Try.antt" "$project/src/Try.antt" || echo '-- Texts to evaluate go here.' > "$project/src/Try.antt"
printf 'pub mod types\npub mod specs\n' > "$project/src/syntax.antt"
python3 - "$crate/src/token.rt" "$crate/src/unicode.rt" > "$project/src/syntax/types.antt" <<'PY'
import re, sys
body = re.search(r"pub enum Kind \{(.*?)^\}", open(sys.argv[1]).read(), re.S | re.M).group(1)
print("-- Made by tools/spec_check.sh from `enum Kind` in src/token.rt, as Rattle would make it.")
print("from Prim.Native.Nat use ℕ")
print("from std.Bool use Bool")
print("from std.List use List, [], ◌∷◌")
print("pub data token-Kind : Type 0 where")
for name, payload in re.findall(r"^\s*(\w+)(\(u32\))?,", body, re.M):
    print(f"  {name} : {'ℕ → ' if payload else ''}token-Kind")
print("pub record token-Token : Type 0 where")
print("  pub kind : token-Kind")
print("  pub length : ℕ")
print("pub record utf8-Decoded : Type 0 where")
print("  pub width : ℕ")
print("  pub valid : Bool")
print("  pub point : ℕ")
for name, items in re.findall(r"^pub const (\w+): \[u32; \d+\] = \[(.*?)\];", open(sys.argv[2]).read(), re.S | re.M):
    numbers = ", ".join(re.findall(r"\d+", items))
    print(f"abbrev pub unicode-{name} : List ℕ")
    print(f"unicode-{name} = [ {numbers} ]")
PY
cp -r "$crate/specs" "$project/src/syntax/specs"
mv "$project/src/syntax/specs/Lib.antt" "$project/src/syntax/specs.antt"
cp -r "$crate/lemmas" "$project/src/syntax/specs/Lemmas"

cd "$project"
status=0
ANTT_CACHE_DIR=$project/cache "$antt" check "$@" src 2>&1 | sed "s|src/syntax/||g" || status=${PIPESTATUS[0]}
echo "exit $status"
exit "$status"
