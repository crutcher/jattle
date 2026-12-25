# A vector loop of the engine makes its lanes' moves at once

## Forecast

Written after reading the engine's loop, `Together` and the contracts of Rattle's `core::simd`, and before the first line of code or proof. Left as it was.

- **The loop, once:** 60 lines of spec, contract and proof (30 to 120). **Each further instruction:** 8 lines (4 to 25). So the kill test (over 60 lines for one instruction) won't fire. I give that 85%.
- **The tie to `Together`:** 60 to 100 lines, once, for any lane function. A register instruction fits as one private move for each lane. Loads and stores need a round for each operand.
- **Likeliest failure:** not the loop, but floats. (1) The cast between `Simd<u64, 8>` and `Simd<f64, 8>` has a contract in `core`, but it is private there, so this crate has to prove its own `transmute`, or go lane by lane (35% that it can't be proved in the time). (2) Rattle
  leaves the bits of a NaN open, so for floats `d[l] = f(a[l], b[l], c[l])` is false as an equation of words. It can hold only up to a NaN's bits (90%).
- **Second likeliest:** slices of a `&mut [u64]` (`&mut d[q .. q + 8]`) leave `take` and `drop` goals that the tactic doesn't close: 20 of the 60 lines.
- **All four instructions with 8-lane vectors, checked to a verdict:** 65%. One lane at a time: 90%.

## Result

Proved, for six instructions of the engine (`Mul`, `Add`, `MulAdd`, `MulAddK` on `Float64`, `AddI` and `XorShrMul` on words) with vectors of eight lanes. **The kill test doesn't fire:** a further instruction takes 15 to 21 lines with the engine's macros, and 8 to 11 with the loop as one function. The first one also pays for what they share: 243 lines for the loop, and 472 for the tie to the model.

`./run.sh` checks everything from the sources (12 s for the proof, 3 minutes in all on a busy machine). `./trial.sh` shows open goals while working, `./count.py` counts the lines, `./fmt.sh` formats.

## The statement

The code is `src/lib.rt`: `step(i, a, b, c, n, d)`, with the engine's macros `each!` and `each_u!` unchanged. Below, `up n` is `n` rounded up to whole vectors, which for a multiple of eight is `n` (`whole` in `proofs/Tie.antt`).

**What the loop does** (`Made` in `specs/Base.antt`). If all four slices have at least `up n` words, then `step` ends without a panic, and

- `d` keeps its length;
- for each lane `l < up n`, `d[l]` is a word that the instruction allows for `a[l]`, `b[l]`, `c[l]`;
- for each `l ≥ up n`, `d[l]` is what it was.

The operands are `&[u64]`, so they can't change, and they can't overlap `d`. Only `lane i` differs between instructions, one line for each (`specs/Lib.antt`):

```antt
lane_of Mul _ _ _ = float λ x y _. mul binary64 (num x) (num y)
lane_of AddI _ u _ = word λ x _ _. (x + u) % 2 ^ 64
```

`word g` allows exactly `g x y z`. `float g` allows each word that is the float `g x y z`, where all NaNs count as one. So for floats it is a relation and not `d[l] = f(a[l], b[l], c[l])`: Rattle doesn't say which NaN an operation gives, and that equation can't be proved from its contracts.

**That the moves are made at once** (`AtOnce` in `specs/Model.antt`, the contract of `step_at_once`). Each lane is a machine of `blocks.Memory`. Its registers are its own, and nobody else sees them. An operand is either in a register or side by side in shared memory. Then there is an `f`, whose every value the instruction allows, such that for any places of `a`, `b`, `c` and `d`, and any state `s` that holds them:

> From `s`, with each of the first `up n` lanes about to do the instruction, some rounds of `at_once` lead to exactly the state in which `d`'s place has the new words, nothing else has changed, and all lanes are done. In each round, every one of those lanes makes one move, and no two of the moves clash (`Calm`). There is one round for each operand in shared memory, and one for the result.

**With all operands in registers it is one round**, so one instruction is one `at_once`. `on_registers` says that for any block of registers, and with `at_once_is_in_turn` also that the same lanes moving one after the other end in the same state.

### How this differs from `Together`

- `Together` is about single moves, each one load, one store or one private step. An instruction with operands in shared memory is several moves for each lane. So it is a sequence of `at_once`, and not one.
- `f` also depends on the lane. For floats the theorem picks the words that this run wrote, since two lanes with the same operands might get NaNs with other bits. For words the instruction allows only one.
- It compares the states before and after. The real loop does all rounds for lanes 0 to 7, then for 8 to 15. The theorem says that the end is the same, not that the steps are.

## What Rattle lacks

1. **A public contract for the cast of a vector between words and floats** (`Simd<u64, N>` to `Simd<f64, N>` and back). `core` has both, proved (`words_to_reals` and `reals_to_words` in `simd/casts.rt`), but as `pub(crate)`. The engine uses `std::mem::transmute`. Its contract is in separation logic, so a caller needs a proof by hand; `core`'s own is in `Casts.antt` and `Rereading.antt` (361 lines), which no other crate can import. **So here `as_floats` and `as_words` cast lane by lane, with `f64::from_bits` and `to_bits`. This is the one place where the loop isn't the engine's.** The compiler turns it into the same vector code: `step` has no instruction that moves a single lane.
2. **A NaN's bits.** `+` and `*` on vectors promise the result up to those.

Everything else was there: `from_slice`, `splat`, `copy_to_slice`, `to_array`, `from_array`, and `+`, `*`, `^`, `>>` on words.

## Lines

Counted by `count.py` as AnTT's formatter breaks them, 100 columns wide, without blank lines, comments and imports. All specs and proofs are 977 lines. The contracts in `src/` aren't counted.

| Once, for every instruction | Lines |
|---|---|
| What a loop promises | 24 |
| One turn of the loop, and the invariant | 60 |
| Loads and casts of eight lanes | 60 |
| Vectors as lists of lanes | 99 |
| **The loop, together** | **243** |
| For each float operation, that it doesn't look at a NaN's bits (`+`, `*`) | 8 |
| The loop as one function, in place of the 60 | 87 |
| The model of a lane, and `AtOnce` | 74 |
| From the loop's promise to `AtOnce` | 398 |
| **The tie, together** | **472** |

| Each instruction | Spec | For the model | Engine's macro: invariant | Proof | **Total** | One function: proof | **Total** |
|---|---|---|---|---|---|---|---|
| `Mul` | 1 | 1 | 4 | 9 | **15** | 6 | **8** |
| `Add` | 1 | 1 | 4 | 10 | **16** | 6 | **8** |
| `MulAdd` | 1 | 1 | 4 | 13 | **19** | 8 | **10** |
| `MulAddK` | 1 | 1 | 4 | 13 | **19** | 8 | **10** |
| `AddI` | 1 | 1 | 4 | 9 | **15** | 6 | **8** |
| `XorShrMul` | 1 | 1 | 4 | 15 | **21** | 9 | **11** |

A macro makes a new loop for each instruction, and Rattle wants an invariant and an answer for each loop, though they only cite the shared lemma `turn`. With `once::each` (`src/once.rt`), a generic function that takes the vector as a closure, the loop is proved once. What is left for an instruction follows its expression: one lemma for each operation.

`MulAddK` and `XorShrMul` were added last, to measure this. They needed one new shared lemma, for a float constant (`same_float`), and no change to the others.

## Forecast against result

| | Forecast | Result |
|---|---|---|
| The loop, once | 60 (30 to 120) | **243.** 60 is right for the turn and the invariant alone. I left out loads, casts and lists of lanes. |
| Each further instruction | 8 (4 to 25) | 15 to 21 with the macros, 8 to 11 as one function |
| Kill test doesn't fire | 85% | It doesn't, for a further instruction |
| The tie to `Together` | 60 to 100 | **472**, about five times as much |
| The cast can't be proved in the time | 35% | Not tried by hand: the cast by lanes avoids it |
| NaN bits make the equation of words false | 90% | It can't be proved, so the statement is up to those bits. The test below saw no NaN with other bits. |
| Goals from slices of a `&mut` | 20 lines | Part of the 60 (`stored` to `beyond` and `after_store` in `Turn.antt`) |
| All four, eight lanes, to a verdict | 65% | Yes, and two more |

## What was tested, and isn't proof

- **Planted faults** (`plants.sh`): 14 edits, 7 in the code, 6 in the statement or the model and 1 in a lemma, are all refused. Each makes a claim false, except the one that claims a NaN's bits, which only can't be proved. So are a hole and an axiom. A refusal only shows that this proof no longer fits.
- **Against scalar code** (`compare.sh`): 1,250,400 lanes, both forms, `n` from 0 to 40, with zeros, infinities, NaNs and subnormals. All agree, and no NaN had other bits.
- **Speed:** `MulAdd` on 512 lanes takes 0.100 to 0.102 ns a lane as proved, and 0.103 to 0.105 ns for a copy of the engine's loop with `transmute` (three runs, machine shared, load about 12). I wouldn't call that a difference. The proved loop has no bounds checks, and the engine's keeps them.

## What isn't covered

- **`exec`.** It has to show that all four slices have `up n` words, also for operands that the instruction doesn't use. It also splits the registers, renames them (`Swap`), and copies a last block that isn't whole. None of that is proved.
- **The engine's `transmute`**, as said above.
- **The other operations.** Those with `-`, `/` or `sqrt` need such lines as `plus` has (8) for each new float operation, and `sqrt` also a lemma for one operand. `Exp` has a loop of its own.
- **`step_at_once` calls the form with the macros.** `once::step` has the same contract as `step` (`Made`), and `at_once_from` takes any `Made`, but no contract here states `AtOnce` for it.
- **`MulAdd` rounds twice,** as the engine's does. It isn't IEEE's fused operation.
- **Lanes from `n` to `up n` are written too,** as in the engine. The theorem says with what.
- **Other tasks.** Only the lanes of one block share the model's memory. Nothing is said of other threads.
- **An executable.** The verdict is on a library: its contracts, its theorem, and that the theorem's code is well typed. `compare.sh` builds without proofs.
