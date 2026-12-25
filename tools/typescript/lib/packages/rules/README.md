# rules: the Bazel rules that build packages

`defs.bzl` has Rattle's `rattle_library` and `rattle_binary` with one more argument, `theories`, and `antt_theory`, for a
package that is an AnTT library.

```starlark
load("@maston.rules//:defs.bzl", "rattle_binary")

rattle_binary(
    name = "app",
    theories = ["@acme.six//:six"],
    deps = ["@rattle//library/std"],
)
```

Rattle asks each crate to list every AnTT library that it or a crate below it uses, all in one order. No package can know
what the others use, so these rules collect that while Bazel loads the build. A program above such crates has to use
these rules too, even if it uses no AnTT library itself.

An axiom has to be listed in `axioms` by every crate that has it below, as in Rattle.
