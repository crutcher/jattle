# walk_unproved: a run of the machine, forwards and backwards

`verne walk FILE` steps through a run by source lines, goes back, and says which line last changed a variable or a field.
It drives the machine of [`eval`](../eval) one move at a time and reads its state, so what it shows is that state.
It is a try-out for RFC 02 and **unproved**: tests are what checks it.

**Use it when** a program prints something wrong and you want to walk back from there, or want to hand someone a moment of a run as a line of text.

**Not for** running programs (use [`cli`](../cli)'s `verne`), and not for a program with `try`, which lowering doesn't take yet.

## Main items

| Module | What it has |
|---|---|
| `lines` | The line of each lowered statement, and the names in scope there. Lowered code has neither. The module lowers the program a second time with marks in it, takes the marks out, and accepts the result only if what is left is the code that runs |
| `run` | `Walk`: `step` (one move), `next`, `enter` (into a call), `out`, `back`, `go` (to any place), and the states it keeps so that going back is fast |
| `look` | Names, values, `watch` and `last_change`, and `ask`, which runs an expression on a copy |
| `text`, `pack` | A moment as a line of text, and back: `save`, `save_short`, `paste` |
| `session` | The commands. `help` lists them |
| `page` | The whole walk as one web page |
| `laws` | The laws, tried at random points |

## Running it

```sh
bazel build //crates/verne/walk:walk_unproved
bazel-bin/crates/verne/walk/walk_unproved docs/frontier/rfc02/walk/week.jl
```

A whole session is in [session.txt](../../../docs/frontier/rfc02/walk/session.txt).

## What the words mean

- **A step** is a stop: a line that is about to run, or a call's return into the middle of a line. `goto N` counts them.
- **`back`** goes to the last line of this call, or of its caller. It depends on the place alone; `undo` goes back over what you typed.
- **A line's end** is a place too. `break if` is asked when a line starts and when one ends, so a condition that the last line of a call makes true is found, "in the middle of a step".
- **A default argument** is computed by code of its own, which has the line of the function's definition.
- **A return** is shown on the line that made the call, also when nothing of that line is left to do.
- **A name of the function around** an inner function is refused there, not guessed: the inner function's code doesn't hold its value.
- **`print`** runs an expression on a copy, with the names in sight. It can't change the run.

## How it is checked

All in [docs/frontier/rfc02/walk](../../../docs/frontier/rfc02/walk):

- `laws.sh` tries 20 laws at random points of every conformance program: going back after `next` or `into` is where you were; a run that was
  walked about in ends as one that wasn't, and as `verne --machine` does; a saved run, pasted, is the same moment and goes on to the same end;
  what `print x` says is what the next line prints; `run back` finds the breaks that `run` found. `make_programs.py` writes more programs.
- `against_verne.py` compares output, errors and exit status with the real binary.
- `lines_against_julia.jl` compares the lines with those of Julia's own lowering.
- `cases.sh` compares fourteen kept sessions, most of which were wrong once.

`back` after `next` is only promised from a line's start, and not across the end of a run that threw.

## Limits

- A saved line is checked against damage when it is pasted, not against a forger: who writes one by hand can put the machine in a state that
  no program reaches. The command `check` runs the program from its start and says whether it comes to that state.
- A pasted line names a version by its format alone. One from another version of Verne is refused if its code or its state differs.
- In a very long function with hundreds of nested blocks, not every block's end is looked for. The walker then says that a line in the middle of a step may be a neighbour.
- A value's text is cut at 1,000 bytes in lists and at 20,000 for `print`.
- A page has the last 4,000 steps at most, and is at most some 24 MB.
- Going back copies the live state, so it takes longer with many live objects, and the kept states take memory: 300,000 live objects took 467 MB.
