# Julia's own tests, as programs (#2551)

Julia's `Test` is one of the last things Verne will run, so its tests are taken apart instead: each
`@test ex` of a test file of the reference Julia becomes a small program that runs the setup `ex` needs
and prints `repr(ex)`, and each `@test_throws T ex` one that ends with `ex`'s error. A comparison
(`a == b`, `a ≈ b`, `a < b <= c`, `A <: B`, `isequal(a, b)`, under a `!` or not) evaluates each term
once, as Test does, and prints the verdict and then each term's `repr`, a line each (#2557): a Verne
that computes both sides wrong in the same way still differs. What a program should give is what the
reference Julia gives when it runs it, never the test's own claim. Verne runs each program twice, by
the recursion and with `--machine`, and agrees only if both do.
`tools/typescript/src/julia_tests.ts` extracts, runs and checks them; `tools/typescript/lib/julia_tests.ts`
says how the setup is picked.

- [`files.txt`](files.txt): the reference Julia's commit the tests are read at, and the files in the
  corpus. It moves with `tools/reference_julia`.
- [`passing.txt`](passing.txt): the expected-pass set, `ID<TAB>HASH` (the program's text's SHA-256, 16
  digits), an id being `PATH:LINE` of the test (`#N` after it for the N-th test on a line). It only
  grows: `julia_tests.ts check` fails for a program in it that no longer agrees with Julia, is no
  longer extracted, or is extracted otherwise; `julia_tests.ts run --update` adds the programs that
  agree. A program leaves the set only by hand, with the reason in the commit. The full presubmit runs
  `check`, after the `verne` binary is built.
- [`known_differences.txt`](known_differences.txt): programs on which Verne is known to differ from
  Julia, `ID # why, #ISSUE`, each for a filed bug. A run counts them as `known`, not `differ`; `check`
  runs them too and fails for one that no longer differs, which then leaves the list.

The programs themselves are generated, not kept: they are a function of the commit and the extractor,
written to `build/julia_tests/programs/` with the last run's report (`build/julia_tests/report.tsv`:
each program's id, verdict, hash and detail). Julia's runs are remembered in the reuse store.

    bazel build //crates/verne/cli/verne
    bun tools/typescript/src/julia_tests.ts run             the files' programs, tallied
    bun tools/typescript/src/julia_tests.ts run --update    the same, and what agrees joins the set
    bun tools/typescript/src/julia_tests.ts check           the set, which must still agree
    bun tools/typescript/src/julia_tests.ts survey          what every test of test/ and stdlib/ needs
    bun tools/typescript/src/julia_tests.ts survey --files  the same, per file: which to add next
    bun tools/typescript/src/julia_tests.ts rank            the last run's blockers, ranked (build/julia_tests/rank.tsv)

`rank` gives each refused program of the last `run` its blockers. One is the refusal code Verne printed
(`[R3001]`, named by #2544's `tests/refusals/registry.tsv`). Until every refusal has a code, a stand-in
is used too: the Base and Core names the program reads that Verne lacks (`x = (NAME)` doesn't run).
Each blocker's row counts:
- the programs it blocks;
- those it alone blocks;
- its step in the greedy order, which frees the most programs at each step.

The feature-order review reads `rank.tsv`.
