# fuzz: proof ledger

What `fuzz` claims, and how each claim stands (#369; the format is `tools/python/proof_ledger.py`'s).

| Id | Claim | Status | Rests on |
|---|---|---|---|
| `fuzz.budget` | `Budget::is_spent` is `specs.spent`: the cases are run or the seconds are used | proved: `is_spent` | |
| `fuzz.stops` | a session stops at its budget | checked: `stops_at_its_budget` | `fuzz.budget` |
| `fuzz.finds` | a session finds a false law, on the case that `check` finds it on | checked: `finds_what_check_finds` | `check.finds` |
| `fuzz.command-line` | `parse` reads the command line as the README says | checked: `reads_the_command_line` | |
