# Packaging

How this repository's crates become packages that any Rattle project can depend on, and how Verne
could depend on others'. Rattle has no package manager. A package here is a Bazel module, so Bazel
does the resolving, fetching and hash checking, and Rattle needs no change.

The tool is `bun tools/typescript/src/packages.ts`. The registry's server and its website aren't in this
repository. What the two agree on is on this page.

## Commands

| Command | What it does |
|---|---|
| `packages.ts pack --member nat` | writes the crate's archive |
| `packages.ts publish [--only a,b] [--dry-run]` | publishes the crates of `den-workspace.toml`, each after what it needs |
| `packages.ts verify [PACKAGE \| --all] [--parallel N]` | proves published versions in clean workspaces, and posts what it found |
| `packages.ts add verne/nat` | in another project: depends on a package |
| `packages.ts new acme/heap`, `sync` | starts a package outside this repository, and writes its Bazel files |

The registry is `--registry` or `$DEN_REGISTRY`, and the token `$DEN_TOKEN` or `~/.config/den/token`.

## Names

A package is `SCOPE/CRATE`, such as `verne/nat`: there is no flat namespace. Both halves match
`[a-z][a-z0-9_]*`. As a Bazel module it is `verne.nat`, with the label `@verne.nat//:nat`. Code
writes only the crate's name, as in `use nat::Nat;`.

Rattle identifies a crate by its bare name, so a program can't link `verne/types` with `acme/types`.
The tool refuses such a pair when it sees one, and Rattle's build rules refuse it across a whole program.

## Which crates

[`den-workspace.toml`](../den-workspace.toml) lists them. A crate needs no manifest of its own: its
dependencies and build attributes come from the `rattle_library` in its `BUILD.bazel`, which has to be written in
literals, and its description from its README's title. A new library goes under `[members]`, or under
`[unpublished]` with a reason, and a test fails until it does. A crate can only depend on published crates.

A crate's tests have to pass from another module, where its files are at `external/verne.NAME+/`. So a test takes
its own path from `file!()`.

## The manifest and the archive

A package outside a workspace has a `den.toml`. The tool writes the same file into every archive:

```toml
[package]
name = "verne/bigint"
version = "0.1.0"
description = "Integers of any size"
license = "MIT"
repository = "https://github.com/crutcher/verne"  # optional
keywords = ["bignum"]                             # optional, at most 8
kind = "library"

[toolchain]
rattle = "3237c1496bb7566637d2bacf51c67d8c984d4e56"

[dependencies]       # the least version that works, as Bazel resolves it
"verne/nat" = "0.1.0"

[test-dependencies]  # crates that only #[test] functions use

[build]              # attributes of rattle_library
large = true
```

`[build]` takes only `const_eval`, `needs_type_depth`, `large`, `proof_megabytes`, `sliced`, `threads`,
`unproved`, `unproved_tests`, `axioms` and `std` (`false` leaves out Rattle's standard library).

The archive, `verne.bigint-0.1.0.tar.gz`, holds the manifest, `README.md`, `PROOFS.md`, the license, `src/`, `specs/`,
`lemmas/` and `proofs/`. It also has the `MODULE.bazel` and `BUILD.bazel` that the tool writes from the manifest, and a registry
refuses an archive whose two files differ from those, or that has any other build file. So no package runs
build code of its own, which Rattle's threat model doesn't defend against.

## What "proved" means

A library that builds can still have a false contract, since some of Rattle's checks run only on a
whole program. So `verify` makes a workspace that holds only the package, and:

1. builds it, which checks its theorem;
2. links it into a small program, and demands a verdict;
3. runs its tests, if it has any.

The record it posts has the verdict (`proved`; `conditional`, if it rests on axioms or unproved modules, which it lists; or
`failed`), the Rattle commit, the resolved dependencies, and the SHA-256 of the compiled contracts and interface. Dependents'
proofs read only those two, so two versions with the same hashes can replace each other without breaking a proof.

`verify` runs the package's tests with only Bazel's sandbox around them. Don't use it on packages from people you don't know.

## Not done yet

- **AnTT packages:** theories with no Rattle code, checked by AnTT alone, on any machine. `kind` is there for them.
- Binaries, drivers, and test packages such as `nat/laws`.
- A rule that a patch release keeps its contracts.
