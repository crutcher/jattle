# Garbage and one Julia move

An engine can delete unreachable objects that have no address, including a cycle.
It must keep the names and allocation counters. In this definition an address
is a root even if nobody has asked for its digits.

## Check from scratch

Run `./check.sh` (30 s). It needs Bun, and finds the checker and its libraries as `../unknown-inputs/antt.sh` does;
`ANTT`, `RATTLE` and `EVAL_WORK` (a scratch directory) say otherwise. It prints the core of the definition and builds a fresh project in the directory it
reports. It checks the entire project with the cache disabled. AnTT trusts native
extensions for numbers, characters and strings, so `trust.clean` is false. To inspect
that field, run `nice -n 19 "$ANTT" report --no-cache -j 2 --process-memory 4GiB src`
in the fresh project. Checking only the local `src` directory leaves out the generated
certificates and [the final theorems](proofs/Whole.antt).

## What to keep

[Relation](src/Relation.antt) says how two states can differ. Choose a set of permitted
names. Include all roots, follow object types and cells, and reserve future names.
[Support](src/Support.antt) spells out the edges through values, code, definitions and
tasks. An interrupt may carry a reference. Ordinary host replies carry only data.
Everything outside the heap stays identical.

* `whole` preserves this relation and the host's view for any thread and permitted input.
  If the caller holds extra values, include them when choosing the set. [The lookup
  theorem](src/Heap.antt) `retained` takes this as an explicit premise.
* `collector` compares transcripts, views and endings for any finite [plan](src/Runs.antt)
  of sweeps. Before each move, supply an ordered heap and a closed mask that covers the
  remaining inputs. [Example](src/Example.antt) deletes a cycle during a write.
* `storage` allows the engine to omit the storage of a fresh, unaddressed, discarded
  allocation while [charging](src/Omit.antt) its maker. [Box](src/Box.antt) shows what
  happens if the address or the counter rule is ignored.

## How the proof scales

The generator adapts the term experiment. It reads typed terms and builds a proof
alongside each expression. A function receives an argument and evidence that its names
are permitted. Applications pass both. Folds propagate that evidence to the branches.
A type variable's identifier gives no right to access the heap. AnTT checks the result
against the public functions. [Perform](src/Perform.antt) then needs one induction on
the verbs. [Move](src/Move.antt) handles scheduling and frame changes.

After a change of the definition, run the same command: the proof is written anew from it. If a data shape changes, run
`EVAL_WORK=RUN_DIRECTORY nice -n 19 bun gen/roots.ts` with the fresh directory
printed by `check.ts`. Review the changes to `Support.antt` and check again.
New kinds of recursion or verbs may need a new case in `gen`. The proof gives
no marking algorithm or rule for choosing when to run finalizers.
