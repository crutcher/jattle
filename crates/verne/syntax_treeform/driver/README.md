# syntax_treeform_driver_unproved: the printer, a tree at a time

Prints trees as Julia source with [`syntax_treeform`](..)'s `source`, and parses each source back with
its `passes`, for the round trip against JuliaSyntax ([`tools/typescript/src/jtree_check.ts`](../../../../tools/typescript/src/jtree_check.ts)
`--rattle`, #755 layer 4). The printer and the check are proved; this driver is unproved because it only
reads and writes, through [`driver`](../../../../tests/driver)'s IO helpers.

## Running it

```sh
bazel build //crates/verne/syntax_treeform/driver:syntax_treeform_driver_unproved
{ printf '(toplevel\n  (call-i\n    a::Identifier\n    +::Identifier\n    1::Integer))\n' | xxd -p | tr -d '\n'; echo; } \
  | bazel-bin/crates/verne/syntax_treeform/driver/syntax_treeform_driver_unproved
# 61202b20310a pass
```

- **Input:** a line for each tree: its `.tree` text, leaves with their kinds (`treeform::read(text, true)`),
  as bytes in hex.
- **Output:** a line for each: `notree` if the text isn't a tree; `none` if the printer has no source
  for it; or the source in hex (`-` if empty), then `pass` if the source parses, by `passes`, to the
  tree less its kinds, else `fail`.

## How it is checked

- **Tests** ([`src/tests.rt`](src/tests.rt)): `respond`, its pure core, on a tree it prints and Verne
  parses back, a part out of its place, and a text that isn't a tree.
- **Against Julia:** `tools/typescript/src/jtree_check.ts --rattle`, which presubmit runs on 2000 programs.
