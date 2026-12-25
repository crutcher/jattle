# crates: Verne's Rattle crates, by group

Every crate of Verne, sorted into the groups decided in
[#770](https://github.com/crutcher/verne/issues/770), each group a directory (#778). Each group's README
lists its crates, and each crate's README says what it offers and how it is checked. Every container
level of `crates/` has a README that links each crate or group inside it; `tools/typescript/src/crate_docs.ts`
checks that, and `tools/typescript/src/group_check.ts` checks the groups' rules.

**Start here to find a utility** before writing one: rebuilding something that already exists, or
misusing it, is the failure this index is for (a `findability` issue when it happens). The tree drills
down: this page, a group's README (every library and lemma library, one row each), a crate's README,
a module, an item. Before proving a general lemma, search for it:
`bun tools/typescript/src/lemmas.ts drop ∷ get_elem?` finds statements by the symbols they mention,
across AnTT's libraries, Rattle's and these crates',
the shared ones first. Mistakes users of these libraries have made are on
[the pitfalls page](../docs/PITFALLS.md); the tools are indexed in [tools/README.md](../tools/README.md).
Outside `crates/`, `tests/driver` (`driver`) is what the drivers that `tools/typescript/src/difftest.ts` runs share: reading standard input, splitting lines and words, writing output, and hex numbers. Proved, for development only, over std's `io::write_all` and `Nat`'s proved text. Beside it, `tests/driver/outcome` (`driver_outcome`) writes how a run ended and what it printed (`put_outcome`, `put_printed`), for the `eval` and `lower` drivers.

How a library's docs are written is [docs/CRATES.md](../docs/CRATES.md)'s.

The groups and their rules:

- **rattle:** generic Rattle tooling, useful to any Rattle project. No Julia or Verne specifics.
- **math:** exact arithmetic and the lemmas under it. The same rule: no Julia specifics.
- **util:** crates that aren't clearly Verne's, but aren't generic either. They stay here until there
  is more information to organise them by.
- **verne:** Julia's pipeline, the project's layers. Anything goes.

A group may depend on the groups listed before it, never on one after it.

## rattle

[rattle/](rattle/): generic Rattle tooling, the bottom of every crate's testing and its shared lemmas.
Its README lists them.

## math

[math/](math/): exact arithmetic, naturals, integers and floats of any size. Its README lists them.

## util

[util/](util/): what isn't clearly Verne's, nor generic: Julia's UTF-8 decoding, identifier
normalization, Unicode tables (printable, grapheme breaks, bidi nesting), numbers as text
(`numtext`), and the `.tree` form of syntax trees. Its README lists them.

## verne

[verne/](verne/): Julia's pipeline, from source to a run, Verne's own layers. Its README lists them.
