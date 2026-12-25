# 0002/0004: a fuzz binary's host

- **Boundary:** the operating system: a fuzz binary's arguments, the clock, what it writes to standard
  output and standard error, the files of a target's corpus, and its exit status.
- **Proxy:** [`fuzz`](../../crates/rattle/fuzz/README.md)'s `options::parse`, which takes the arguments as
  bytes, and its `session`, which takes the corpus as a list of files and the time as a number, and gives
  back what to say and which files to save as `Effect`s. Neither does I/O. That a budget is spent exactly when it says so is proved (`Budget::is_spent`, ledger
  row `fuzz.budget`). The rest of what a session does is tested, not proved.
- **Host:** `fuzz::host`. `start` reads the arguments, and writes the targets' names or what is wrong with
  the command line. `run` reads the corpus, asks the session for a case, gives it the time, has it run the
  case and shrink it if it failed, and performs the effects, until there is no next case. Accepted by inspection.
- **What the host does outside the proxy:** it makes the corpus's directory, says itself what it can't
  read or write (exit status 2), and keeps the file `running`. Before each case it writes there how to
  run the case again (`Case::describe`), in place and padded, and it removes the file at the end. This is
  no `Effect` because it has to be on disk before the case runs, since the case may end the process.
  Moving a leftover `running` to `stopped-HASH` is the session's, as an `Effect`.
- **Tests:** `fuzz_tests` runs sessions against `fuzz::memory`, a second host, which has no `running`. Its
  `keeps_a_corpus_on_disk` runs the real host on a directory: a find is saved and replayed, leftover
  `running` files are moved and the run's own is removed, and a damaged find or a corpus that can't be
  made gives 2. That a killed run leaves its case in `running` has been checked by hand only.
- **Upstream gap:** `std::io::write` is partial, so no host that prints can be total (#959).
