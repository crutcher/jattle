# The brief for a function with memory

Read `BRIEF2.md` first: its rules, traps and log hold here too. This page says what is different.

**The claim** is `Reverse_right` or `Search_right` in `src/MemStatements.antt`. You may not change it. The machine is the same, with a heap beside it:

| File | What it holds |
|---|---|
| `src/Heap.antt` | the heap, `hstep` and `hsteps`: a read is a primitive that looks into the heap, a write is a step of its own |
| `src/HLogic.antt` | the rules, as in `Logic.antt`: `HGoes`, `hgo`, `hvia`, `hhere`, `htrimmed`, `hloop` (`ls` and `lv` are the slots and values to keep) |
| `src/MemImage.antt` | the lowered bodies; `reverse_fn` and `searchsortedfirst_fn`. The image is `base.MemImage.image`, not `base.Image.image` |
| `src/MemEdges.antt` | closed runs, checked against rc1 |
| `export/trace.jl` | steps of a real run, with `-dN` for the depth |

**`look.sh` doesn't know the heap.** Before the proof, give your copy a way to show a heap run at variables up to the first undecided test or read: at `[ vector t 2 n, memory ]`-like heaps, or with the answer to a read given by hand, as `=` does now. Keep it small, and hand it over.
There is no non-stopping `ifelse` for heap runs either: if one stops you, `Fast.antt` shows how it was proved.

In the claim the heap `h` is a variable and `Holds` gives two equations about `nth h a` and `nth h m`: rewrite with them. After a write the heap is what `write` gives; you will want lemmas that say what `nth` is after a `write`, at the same place and at another.
