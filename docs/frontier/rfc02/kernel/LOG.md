# Log of `kernel`

## Forecast (written 2026-12-25 11:50 UTC, before the work; not changed since)

What I had read: the brief, the shared rules, the toy (`BootKernel.jl`), its loans, `bold.md`, `recorded-choices.md`, `disp.jl`, and section 4c of the plan. No C source of Julia yet, and no `SHAPES.md`.

| | Question | My guess |
|---|---|---|
| F1 | The image: every module of rc1's `Base`, with types and lowered code | 80 to 150 MB, loaded in under 0.2 s; about 25,000 methods |
| F2 | Method choice, judged by the recorded choices, with specificity rules of our own | 99.5% right, none wrong, under 40 given up |
| F3 | Pure primitives: wrong at the first fuzz run | 3 rows of 60, mostly NaN bits and shifts |
| F4 | `println(1 + 1)` through `Base`'s own source | by 17:00 UTC |
| F5 | Programs of 204 that print what rc1 prints, rc1 lowering them | 165 |
| F6 | A step | 60 ns with our own values, unproved |
| F7 | The likeliest cause of failures | definitions of types and methods at run time (`_typebody!`, partitions of bindings, world ages), not printing |
| F8 | The likeliest thing to be stuck on | type intersection, and the layout of a new type |

## Where it stands

## What is proved or measured, and where

## Decisions, with reasons

- **K1. Memory is one flat array of 64-bit words, and an object is laid out as rc1 lays it out** (a tag word with its type, then its bytes). `SHAPES.md` wasn't there at 11:45 UTC, and the image can't be designed without this choice.
  Reasons: `Base` reads addresses (string bytes, a type's layout record, `Memory` through pointers), so a kernel of typed objects has to answer byte questions anyway; the image then *is* memory, and loading is reading a file;
  each C function can be read off Julia's C source line by line. Addresses are the same in every run (the image's place is fixed, and allocation only counts up). The price: nothing says that an address stays inside its object but our own check.
- **K2. The kernel is written in Rattle's Rust dialect** (`#![dialect(Rust)]`). There an overflow or a bad index panics, where plain unproved Rattle would run on with a wrong value.
- **K3. A value in a register is a pair: its type, and either its bits (for plain types of 8 bytes or less) or its address.** So arithmetic allocates nothing. In memory it has Julia's form.

## What failed, and why

## Next step

The exporter: walk rc1's own heap from `Main`, `Base` and `Core`, and write it as an image.
