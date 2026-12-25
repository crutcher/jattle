# Programs with tasks, on one thread. None waits for the clock or for anything else outside: whatever a task waits for, another one does.
fails(f, T) = try f(); false catch e; e isa T end
S(x) = Symbol(x)

# ---- a task's life
t001() = (t = Task(() -> 42); (istaskstarted(t), istaskdone(t), fetch(schedule(t)), istaskstarted(t), istaskdone(t)))
t002() = fetch(@async 1 + 2)
t003() = (t = @async error("no"); e = try fetch(t); 0 catch e; e end; (e isa TaskFailedException, e.task === t, istaskfailed(t), t.result isa ErrorException))
t004() = (t = @async nothing; wait(t); (istaskdone(t), istaskfailed(t), fetch(t) === nothing))
function t005()
    out = Int[]
    a = @async (push!(out, 1); yield(); push!(out, 3))
    b = @async (push!(out, 2); yield(); push!(out, 4))
    wait(a); wait(b)
    (out...,)
end
function t006()
    out = Int[]
    @sync for i in 1:4
        @async push!(out, 10i)
    end
    (out...,)
end
t007() = fails(() -> @sync(@async error("a")), CompositeException)
t008() = (t = current_task(); u = fetch(@async current_task()); (t === current_task(), u !== t, istaskdone(u)))
function t009()
    task_local_storage(:a, 1)
    inner = fetch(@async (haskey(task_local_storage(), :a), task_local_storage(:a, 2)))
    (inner, task_local_storage(:a))
end
function t010()
    t = Task(() -> (try; wait(); catch e; e isa InterruptException ? :stopped : :other; end))
    schedule(t); yield()
    schedule(t, InterruptException(); error = true)
    fetch(t)
end
t011() = fails(() -> wait(current_task()), ConcurrencyViolationError)
t012() = (t = Task(() -> 1); schedule(t); wait(t); fails(() -> schedule(t), ErrorException))
function t013()
    seen = Symbol[]
    t = @async try; push!(seen, :work); error("x"); finally; push!(seen, :cleanup); end
    fails(() -> wait(t), TaskFailedException) && (push!(seen, :failed); (seen...,))
end
function t014()
    f(n) = n < 2 ? n : (a = @async f(n - 1); b = f(n - 2); fetch(a) + b)
    f(6)
end
t015() = (t = @async (yield(); yield(); 5); n = 0; while !istaskdone(t); yield(); n += 1; end; (fetch(t), n > 0))

# ---- channels
function t021()
    c = Channel{Int}(2)
    put!(c, 1); put!(c, 2)
    (isready(c), take!(c), take!(c), isready(c), isopen(c))
end
function t022()
    c = Channel{Int}(0)
    t = @async for i in 1:3; put!(c, i^2); end
    r = (take!(c), take!(c), take!(c)); wait(t)
    r
end
t023() = sum(Channel(c -> foreach(i -> put!(c, i), 1:5)))
t024() = (Channel(c -> (put!(c, 'a'); put!(c, 'b')))...,)
function t025()
    c = Channel{Any}(1); close(c)
    (isopen(c), fails(() -> put!(c, 1), InvalidStateException), fails(() -> take!(c), InvalidStateException))
end
function t026()
    c = Channel{Int}(3); put!(c, 1); put!(c, 2); close(c)
    (take!(c), take!(c), fails(() -> take!(c), InvalidStateException))
end
function t027()
    c = Channel{Int}(1)
    t = @async (put!(c, 1); put!(c, 2); put!(c, 3); :sent)
    yield(); a = (istaskdone(t), take!(c), take!(c), take!(c))
    (a, fetch(t))
end
function t028()
    c = Channel(c -> (put!(c, 1); error("broken")))
    (take!(c), fails(() -> take!(c), TaskFailedException))
end
t029() = (c = Channel{Int}(1); put!(c, 7); (fetch(c), fetch(c), take!(c), isready(c)))
function t030()
    work, done = Channel{Int}(4), Channel{Tuple{Int,Int}}(4)
    for w in 1:2
        t = @async for x in work
            put!(done, (w, x))
            yield()
        end
        errormonitor(t)
    end
    foreach(i -> put!(work, i), 1:4); close(work)
    sort!([take!(done)[2] for _ in 1:4]) == [1, 2, 3, 4]
end
t031() = (c = Channel{Int}(1); t = @async take!(c); yield(); a = istaskdone(t); put!(c, 3); (a, fetch(t)))
t032() = (c = Channel{Int}(1); t = @async (put!(c, 1); 5); bind(c, t); wait(t); (take!(c), isopen(c)))

# ---- conditions, events, locks
function t041()
    c = Condition(); t = @async wait(c)
    yield(); n = notify(c, :hello)
    (n, fetch(t))
end
function t042()
    c = Condition(); ts = [@async(wait(c)) for _ in 1:3]
    yield(); a = notify(c, 1; all = false); b = notify(c, 2)
    (a, b, map(fetch, ts) == [1, 2, 2])
end
function t043()
    e = Base.Event(); t = @async (wait(e); :past)
    yield(); a = istaskdone(t); notify(e)
    (a, fetch(t), (wait(e); true))
end
function t044()
    l = ReentrantLock(); out = Int[]
    t = lock(l) do; u = @async lock(() -> push!(out, 2), l); yield(); push!(out, 1); u; end
    wait(t); ((out...,), islocked(l))
end
t045() = (l = ReentrantLock(); lock(l); lock(l); a = islocked(l); unlock(l); b = islocked(l); unlock(l); (a, b, islocked(l)))
t046() = (l = ReentrantLock(); fails(() -> unlock(l), ErrorException))
t047() = (l = ReentrantLock(); lock(l); r = fetch(@async trylock(l)); unlock(l); (r, trylock(l)))
function t048()
    s = Base.Semaphore(2); now, most = Ref(0), Ref(0)
    @sync for _ in 1:5; @async Base.acquire(s) do; now[] += 1; most[] = max(most[], now[]); yield(); now[] -= 1; end; end
    (most[], now[])
end
function t049()
    c = Threads.Condition(); ready = Ref(false)
    t = @async lock(c) do; while !ready[]; wait(c); end; :ready; end
    yield(); lock(c) do; ready[] = true; notify(c); end
    fetch(t)
end
t050() = (c = Condition(); t = @async wait(c); yield(); notify(c, ErrorException("e"); error = true); fails(() -> fetch(t), TaskFailedException))

# ---- threads, of which there's one
t061() = fetch(Threads.@spawn 6 * 7)
t062() = (x = Threads.Atomic{Int}(0); Threads.@threads for i in 1:5; Threads.atomic_add!(x, i); end; x[])
t063() = (Threads.nthreads(), Threads.threadid(), Threads.threadpool())
t064() = (ts = [Threads.@spawn(i^2) for i in 1:4]; sum(fetch, ts))
mutable struct Counter; @atomic n::Int; end
t065() = (c = Counter(0); @sync(for _ in 1:3; Threads.@spawn @atomic c.n += 1; end); (@atomic c.n))
t066() = (l = Threads.SpinLock(); lock(l); a = trylock(l); unlock(l); (a, trylock(l)))

# ---- several of these at once
t071() = (t = @task yieldto(p, :from_t); p = current_task(); a = yieldto(t); (a, istaskdone(t)))
function t072()
    c = Channel{Int}(0); t = @async (try; take!(c); catch e; e isa InvalidStateException ? :closed : :other; end)
    yield(); close(c)
    fetch(t)
end
function t073()
    outer = @async (inner = @async error("deep"); wait(inner))
    e = try wait(outer) catch e; e end
    (e isa TaskFailedException, e.task === outer, outer.result isa TaskFailedException, outer.result.task.result isa ErrorException)
end
function t074()
    e = try @sync begin; @async error("a"); @async 1; @async error("b"); end catch e; e end
    (e isa CompositeException, length(e), all(x -> x isa TaskFailedException, e))
end
function t075()
    a, b = Channel{Int}(0), Channel{Int}(0)
    @async for x in a; put!(b, x + 1); end
    r = 0
    for i in 1:3; put!(a, i); r += take!(b); end
    close(a)
    r
end
function t076()
    function primes(n)
        all = Channel{Int}(0)
        @async (foreach(i -> put!(all, i), 2:12); close(all))
        c, found = all, Int[]
        for _ in 1:n
            p = take!(c); push!(found, p)
            let from = c, to = Channel{Int}(0)
                @async (for x in from; x % p == 0 || put!(to, x); end; close(to))
                c = to
            end
        end
        found
    end
    (primes(4)...,)
end
t077() = (l = ReentrantLock(); n = Ref(0); @sync(for _ in 1:4; @async lock(l) do; m = n[]; yield(); n[] = m + 1; end; end); n[])
t078() = (c = Channel{Int}(2); t = @async (for i in 1:4; put!(c, i); end; close(c)); (collect(c)..., istaskdone(t)))
t079() = (t = @async throw(ArgumentError("x")); e = try fetch(t) catch e; e end; e.task.exception isa ArgumentError)
t080() = (o = OncePerProcess{Int}(() -> 3); (o(), o()))
t081() = (o = OncePerTask{Int}(() -> 4); (o(), fetch(@async o())))
t082() = (ts = map(i -> (@async (yield(); i)), 1:3); waitall(ts); sum(fetch, ts))
t083() = (ts = [@async(1), @async(wait(Condition()))]; (done, rest) = waitany(ts); (length(done), length(rest), done[1] === ts[1]))
t084() = fails(() -> wait(@async wait(current_task())), TaskFailedException)
t085() = (r = Ref(0); t = Task(() -> (r[] = 1; yield(); r[] = 2)); schedule(t); yield(); a = r[]; wait(t); (a, r[]))
t086() = (x = Base.ScopedValues.ScopedValue(1); a = Base.ScopedValues.with(() -> fetch(@async x[]), x => 5); (a, x[]))
t087() = (e = Base.Event(true); notify(e); wait(e); t = @async (wait(e); 1); yield(); a = istaskdone(t); notify(e); (a, fetch(t)))
t088() = (c = Channel{Int}(1); t = @async (sleepless = 0; while !isready(c); sleepless += 1; yield(); end; take!(c)); yield(); yield(); put!(c, 8); fetch(t))
t089() = (t = @async 1; wait(t); (t.sticky, t.donenotify === nothing, Base.istaskfailed(t)))
t090() = (n = Ref(0); ts = [@async((yield(); n[] += i)) for i in 1:20]; foreach(wait, ts); n[])
