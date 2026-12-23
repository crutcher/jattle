# What every crate has

The baseline that every crate meets: libraries, binaries, drivers, test packages and conformance
checks (#234). A foundation library meets the stricter standard of [LIBRARIES.md](LIBRARIES.md) on
top of this. `tools/python/crate_docs.py` checks the parts that can be checked, and presubmit runs it.

A crate is a package with a `rattle_library` or `rattle_binary` and a `src/`. Its **kind** decides
what its README holds:

| Kind | Which crates | Examples |
|---|---|---|
| **library** | any other `rattle_library` | `crates/math/nat`, `crates/verne/lexer` |
| **test package** | a package named `tests` or `laws`, or under `tests/conformance` | `crates/math/nat/laws`, `tests/conformance/parser/check` |
| **binary** | a `rattle_binary`, or a library whose name ends in `_unproved` | `crates/math/nat/driver`, `tests/driver` |

## The README

`README.md` beside the crate's `BUILD.bazel`. Agents are its main readers: it says what the crate is
for, where to look next, and what was checked, so that nobody has to read the source to find out.

**Every crate:**

- **The title,** `# NAME: what it is`, where NAME is the crate's name in its `BUILD.bazel`.
- **A summary paragraph:** what the crate does, and what uses it.
- **`## How it is checked`:** what is proved, what is tested and how (tests, laws, the differential
  test, conformance, mutation runs), and what isn't checked. Say plainly what is unproved, such as
  an `_unproved` target or code under `#[cfg(test)]`.

**A library also has:**

- **`**Use it when**`** and **`**Not for**`**, in the summary.
- **What it offers:** a module map, or a table of its surface with each contract in words.
- **`## Pitfalls`:** misuse that has happened, and what to do instead. "None recorded yet" is a
  valid entry; delete nothing from it that is still true.

**A test package also has:**

- **`## What it checks`:** which crate, which claims, and on what data.
- **`## Running it`:** the command, and how to read a failure.

**A binary also has:**

- **`## Running it`:** the command, its input and its output.
- If it is `_unproved`, why it is, and what would let it be proved (an issue).

Sections beyond these are welcome. A crate's own topics (Semantics, Representation, Proofs) go
between the summary and **How it is checked**.

## Beyond the README

- **Modules** start with a header comment: one summary line, then what the module is for.
- **Public items** have a one-line summary and their contract in words.
- **A proved library** has tests or laws beyond its proofs, and each claim was checked by planting a
  bug and seeing the build refuse it.
- **A proof ledger:** a top-level library crate has `PROOFS.md`, one row per claim it makes, with
  its status and what it rests on (#369). `tools/python/proof_ledger.py` checks it, and `tools/python/crate_docs.py`
  checks that it exists. The README's **How it is checked** tells the story, and the ledger lists the
  claims.
- **Size:** under `tools/python/crate_size.py`'s budget, or with an issue to split it (#143).
- **Listed:** a library or lemma library has a row in [LIBRARIES.md](LIBRARIES.md); a tool, in
  [tools/README.md](../tools/README.md).
