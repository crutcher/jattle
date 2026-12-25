# The recorded questions (RFC 02): Verne's `types`, `dispatch` and `ir` against rc1's recorded method choices

A toy kernel ran 191 programs with Julia's own `Base` as data and logged each method choice that rc1 made for it: 7,589 distinct ones, by 1,173 methods.
Here the shipped, proved functions of `types` and `dispatch` answer the same choices, and `ir` is asked to hold the methods' lowered code. `results.txt` has the counts.

| File | What it does |
|---|---|
| `split.py` | Gives each distinct choice to the first program that made it |
| `export.jl`, `export.sh` | In rc1: runs the program, then writes each call's type, **every** method of that function, rc1's answer for each, and why (`l c w b d`, `V U`). `HOIST=1` moves a `where` inside a signature to its front |
| `crates/verne/dispatch/choices` | The driver (unproved): builds stores from the export, asks `is_subtype_fast`, `search`, `search_open`, `sub_env`, `beats` and `dispatch` |
| `tally.py`, `readings.py`, `yes.py` | Verne's answers against rc1's: by choice and test, by what a give-up is taken to mean, by a signature's features |
| `gaps.py`, `programs.py` | What each choice still needs, and what each piece unlocks, alone and in order; whole programs |
| `ir.jl`, `ir.sh`, `irtally.py` | The same for lowered code; `crates/verne/ir/holds` builds each method that fits and asks `well_formed` |
| `defect.x` | The smallest case of a variable that stands for a value: rc1 says yes, `sub_env` gives up, and the completeness theorem's premises hold |

To run it again (`RUNS` holds the folders `run` and `unsupported` of the toy's `.stats` files; `EXP` is an empty folder):

```sh
bazel build //crates/verne/dispatch/choices:choices_unproved //crates/verne/ir/holds:holds_unproved
python3 split.py RUNS/run RUNS/unsupported tests/conformance EXP; ./export.sh EXP
for x in EXP/*.x; do choices_unproved < $x > ${x%.x}.a; done
python3 tally.py EXP; python3 readings.py EXP; python3 yes.py EXP; python3 gaps.py EXP run-many_methods lazy
STATS=RUNS ./ir.sh EXP; python3 irtally.py EXP methods.txt; cat EXP/*.ir | holds_unproved
```
