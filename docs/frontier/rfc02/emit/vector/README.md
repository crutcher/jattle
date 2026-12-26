# A compiled read through a vector

The [reader](../reader) supplies a view of two objects in the heap.
[ReadPath](specs/Read.antt) admits any heap satisfying that view and
any caller stack. The [row proof](specs/Row.antt) uses it twice for the
size, once for the memory reference and again for the element. An index
must pass both a signed test and the unsigned bounds check. The compiled
round stops before the next test, leaving the exit to the reader.

The executable adapter represents one top-level activation in the fixed
programs image. It starts just after the dispatch move. Its cursor must
be zero to enter a row. The partial round stays in the reader until the
next head. Both modes use the same prefix proof in `jump::drive`.

From the parent folder, `nice -n 19 bun emit.ts` generates and checks
the row, and `nice -n 19 bazel test --jobs=2 //docs/frontier/rfc02/emit/vector:vector_jump_test`
compares every field at successive budgets. There is no vector write,
alias update, file checkpoint or general array dispatch here.
