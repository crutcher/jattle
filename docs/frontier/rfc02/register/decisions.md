# Decisions

| Id | Status | Decision | Pick, and who decided | Why, and what lost |
|---|---|---|---|---|
| D1 | decided | Where `Base` comes from | Julia's own source, as data; our own parser and lowerer stay. napes, 2026-12-25 | Lost: Julia's parser and lowerer as data too (crutcher/verne#1805 keeps the idea), and writing the library by hand |
| D2 | decided | Trees or data | The step on plain data is the definition; a tree is a view of it. Both sessions that tried, 2026-12-25 | 108 lines over data against 137 and 197 over trees, for three facts; a tree can't be saved or run |
| D3 | open | Which machine is the definition of Julia | the step of `rfc02/definition`, with `Base` as input | Against: today's shipped machine, extended; or both, tied by a theorem |
| D4 | open | What a limit means | it stops the run, and a program sees one only if the host throws it in | Against: Julia's catchable overflow by default; depth as part of the meaning (M1) |
| D5 | open | Which lowered `Base` counts | the code that 1.14.0-rc1 lowers, as a file; ours is checked against it by running both | Against: ours, once it lowers `Base` (25% today). C5 speaks of rc1's |
| D6 | open | What a value is | a tree; bytes only for raw pointers | Against: bytes everywhere, as in C. Dear to reverse |
| D7 | open | How finished work reaches `main` | piece by piece as `float` pull requests; `rfc02/next` isn't merged with `main` any more | Against: weekly merges, 49 conflicting files now |
| D8 | open | What runs next | first a count of programs that the definition gets right, then five sessions that settle the shapes | Against: an engine at once. The red team: we might prove it against a wrong definition |
