# Programs that leave: rc1 runs each in a process of its own. Compared: the exit status, and what was written to the streams 1 and 2 by then, so also
# the order of exit hooks and of the finalizers that the end of a program runs.
mutable struct Fin; n::Int; end
keep(n) = (a = Fin(n); finalizer(x -> print("fin", x.n, " "), a); a)
x001() = exit(3)
x002() = (print("a"); atexit(() -> print("one ")); atexit(() -> print("two ")); print("b "); exit())
x003() = (atexit(n -> print("status ", n)); exit(7))
x004() = (keep(1); keep(2); keep(3); print("end "); exit(0))
x005() = (keep(1); atexit(() -> print("hook ")); keep(2); exit(1))
x006() = (try; exit(4); catch; print("caught"); finally; print("finally"); end)
x007() = (atexit(() -> (print("first "); exit(9))); atexit(() -> print("second ")); exit(2))
x008() = (atexit(() -> error("in a hook")); atexit(() -> print("still ")); exit(5))
x009() = (a = keep(1); finalize(a); print("then "); exit(0))
x010() = (println("out"); println(stderr, "err"); exit(256 + 6))
x011() = (atexit(() -> atexit(() -> print("late "))); exit(0))
x012() = (t = @async (print("task "); exit(8)); wait(t); print("never"))
x013() = (foreach(i -> i == 3 ? exit(i) : print(i), 1:5))
x014() = (atexit(() -> keep(9)); keep(1); exit(0))
