# Packaging

How this repository's crates become packages that any Rattle project can depend on, and how Verne
could depend on others'. Rattle has no package manager. A package here is a Bazel module, so Bazel
does the resolving, fetching and hash checking, and Rattle needs no change.

There are two kinds: a **Rattle crate** (`library`), and an **AnTT library** (`theory`), which is definitions and proofs with
no code. An AnTT library has no foreign functions and no target, so it holds on any machine. AnTT alone checks it, in
seconds, and it needs no Bazel to use. Rattle crates can state contracts with it and prove with it.

The tool is `bun tools/typescript/src/packages.ts`. The registry's server and its website aren't in this
repository. What the two agree on is on this page.

## Commands

| Command | What it does |
|---|---|
| `packages.ts pack --member nat` | writes the crate's archive |
| `packages.ts publish [--only a,b] [--dry-run]` | publishes the crates of `den-workspace.toml`, each after what it needs |
| `packages.ts verify [PACKAGE \| --all] [--parallel N]` | proves published versions in clean workspaces, and posts what it found |
| `packages.ts add verne/nat` | in the folder of what uses it: a package, a Bazel module that uses Rattle, or an AnTT project |
| `packages.ts new acme/heap [--theory]` | starts a crate, or an AnTT library, that checks as it is |
| `packages.ts sync` | writes what `den.toml` stands for: Bazel files, or the AnTT libraries that a project mounts |

The registry is `--registry` or `$DEN_REGISTRY`, and the token `$DEN_TOKEN` or `~/.config/den/token`.

## Names

A package is `SCOPE/CRATE`, such as `verne/nat`: there is no flat namespace. A scope matches `[a-z][a-z0-9]*`, and what follows
`[a-z][a-z0-9_]*`. As a Bazel module it is `verne.nat`, with the label `@verne.nat//:nat`. Rattle code
writes only the crate's name, as in `use nat::Nat;`.

AnTT texts write the scope too: `acme/six` is the library `acme_six`, as in `from acme_six.Laws use f`. A scope has no `_`, so
that splits one way only, and one text can use `acme/six` and `other/six` together. AnTT would also take `acme.six`, but a Rattle crate's logic
allows no dot in a library's name. The libraries in the scope `antt` are AnTT's own, and keep their names: `antt/solver` is `solver`.

Rattle identifies a crate by its bare name, so a program can't link `verne/types` with `acme/types`.
The tool refuses such a pair when it sees one, and Rattle's build rules refuse it across a whole program.

## Which crates

[`den-workspace.toml`](../den-workspace.toml) lists them. A crate needs no manifest of its own: its
dependencies and build attributes come from the `rattle_library` in its `BUILD.bazel`, which has to be written in
literals, and its description from its README's title. A new library goes under `[members]`, or under
`[unpublished]` with a reason, and a test fails until it does. A crate can only depend on published crates.

A crate's tests have to pass from another module, where its files are at `external/verne.NAME+/`. So a test takes
its own path from `file!()`.

## AnTT libraries

`packages.ts new acme/six --theory` makes one, and `antt check src` checks it. In an AnTT project, `add` fetches a library and all
that it needs into `.den/`, links AnTT's own libraries there, and mounts them in `antt-project.json`. Commit `den.toml` and
not `.den/`; `sync` makes that again.

A Rattle crate lists the AnTT libraries that its specs and proofs import:

```starlark
load("@den.rules//:defs.bzl", "rattle_library")

rattle_library(
    name = "sixfold",
    theories = ["@acme.six//:six"],
    deps = ["@rattle//library/std"],
)
```

Rattle asks every crate above that one to list `six` too, and all of the libraries in one order. No package can know what
the others use, so `den/rules`, a small package of Bazel rules, collects that as Bazel loads the build. Its source is
[`lib/packages/rules/`](../tools/typescript/lib/packages/rules/). Every package uses it, and so must a program above one that has `theories`.

In a workspace, `[theories]` lists the folders of AnTT libraries. The manifest comes from the library's own
`antt-project.json`, whose mounts have to be AnTT's libraries or other members. A crate's come from its `rattle_logic`.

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
rules = "0.1.0"      # the version of den/rules

[dependencies]       # the least version that works, as Bazel resolves it
"verne/nat" = "0.1.0"

[test-dependencies]  # crates that only #[test] functions use

[theories]           # AnTT libraries
"acme/six" = "0.1.0"

[build]              # attributes of rattle_library
large = true
```

An AnTT library has `kind = "theory"`, `antt = ["std", "native"]` under `[toolchain]` for AnTT's own libraries that it mounts,
`[theories]`, and under `[build]` only `axioms`. Its archive has `src/` alone, all `.antt`, and an `antt-project.json` that the tool writes.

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

For an AnTT library, `verify` has the pinned Rattle's own `antt` check it and everything below it from their sources, in an empty
cache. A hole is refused, and so is any axiom that the manifest doesn't list, wherever below it that is. Then it builds
the library into a Rattle crate's logic. The record has the axioms and native extensions, and a hash of AnTT's interface of the library, which
a new proof leaves alone and a new statement changes.

`verify` runs the package's tests with only Bazel's sandbox around them. Don't use it on packages from people you don't know.

## Not done yet

- **Mathlib's port** is far over the archive's limit of 20 MB, so it would have to be many packages.
- **A lock file for AnTT projects.** `sync` takes the versions that `den.toml` gives, and trusts the registry not to change one.
- Binaries, drivers, and test packages such as `nat/laws`.
- A rule that a patch release keeps its contracts.
