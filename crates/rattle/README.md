# rattle: generic Rattle tooling

The crates any Rattle project could use: the testing stack and its matchers, test files and corpora,
the shared lemmas, and how values show themselves in failures. The group's rule (#770): no Julia or
Verne specifics, and no dependency on a later group (math, util, verne). `tools/python/group_check.py`
checks both; the breaks still listed in `tools/python/group_check_exceptions.txt` name the layer of
#778 that removes each.

| Crate | What it is |
|---|---|
| [testkit](testkit) | The bottom of the testing stack: a test's `Recorder` and a seeded `Rng`. |
| [check](check) | Property tests in Hypothesis's style: generators over a stream of choices, with shrinking. |
| [expect](expect) | googletest-style matchers for Rattle tests: `expect_that!`, `eq`, `elements_are!`. |
| [testfiles](testfiles) | Files a test reads, embedded through `bazel/files.bzl`'s `rattle_files`. |
| [corpus](corpus) | A conformance corpus: source files beside what each should give, run against a checker. |
| [facts](facts) | Lemmas about ℕ, bits, lists and binary64, proved once for every crate. |
| [show](show) | `Text` and `Show`, how values write themselves into failure messages. Its base 2–62 digit alphabet is Julia's, and is to move to util (#770). |
