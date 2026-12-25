# Decisions

| Id | Status | Decision | Pick, and who decided | Why, and what lost |
|---|---|---|---|---|
| D1 | decided | Where `Base` comes from | Julia's own source, as data; our own parser and lowerer stay. napes, 2026-12-25 | Lost: Julia's parser and lowerer as data too (crutcher/verne#1805 keeps the idea), and writing the library by hand |
| D2 | decided | Trees or data | The step on plain data is the definition; a tree is a view of it. Both sessions that tried, 2026-12-25 | 108 lines over data against 137 and 197 over trees, for three facts; a tree can't be saved or run |
