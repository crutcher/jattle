# 0002/0004: a fuzz binary's host

- **Boundary:** the operating system: a fuzz binary's arguments, the clock, what it writes to standard
  output and standard error, and its exit status.
- **Proxy:** [`fuzz`](../../crates/rattle/fuzz/README.md)'s `options::parse`, which takes the arguments as
  bytes, and its `session`, which takes the time as a number and gives back what to say as `Effect`s.
  Neither does I/O. That a budget is spent exactly when it says so is proved (`Budget::is_spent`, ledger
  row `fuzz.budget`). The rest of what a session does is tested, not proved.
- **Host:** `fuzz::host`. `start` reads the arguments, and writes the targets' names or what is wrong with
  the command line. `run` asks the session for a case, gives it the time, has it run the case, and performs
  the effects, until there is no next case. Accepted by inspection.
- **Tests:** `fuzz_tests` runs sessions against a host in memory. The real host has been run by hand only,
  through `nat_fuzz`.
- **Upstream gap:** `std::io::write` is partial, so no host that prints can be total (#959).
