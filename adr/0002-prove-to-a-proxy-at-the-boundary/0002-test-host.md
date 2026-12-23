# 0002/0002: the test host

- **Boundary:** a test's output: what it writes to standard error when a check fails, and its exit status.
- **Proxy:** `testkit`'s `Log` and `Failure`: a test's failures as data, written by a body that can't do
  I/O (`Env::check`; [0005](../0005-test-environments/README.md)).
- **Host:** `Log::finish`: it writes the log's failures and a count to standard error, through
  `show::report`, and gives the exit status, 0 exactly when nothing failed (proved). Accepted by
  inspection.
- **Tests:** `testkit`'s own tests run on the runner and check the logs of inner runs; planted bugs
  (dropping a body's `Err`, losing a failure's newline) fail them.
- **Upstream gap:** `std::io::write` is partial, so no host that prints can be total, and a body written
  in a test function is partial unless it says `total_if { ⊤ }` (#959).
