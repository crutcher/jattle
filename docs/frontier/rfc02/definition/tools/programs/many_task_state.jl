# Task fields and switches on one worker. Run with tools/compare.py.
# The waiter in t116 blocks before the parent yields to the fresh target.
# No external wakes or timing assumptions.
using Base.ScopedValues
const depth = ScopedValue(0)

# Change the inherited scope before start. The grandchild inherits the change.
function t101()
    t = Task(() -> (depth[], fetch(@async depth[])))
    t.scope = @with depth => 7 Core.current_scope()
    (fetch(schedule(t)), depth[])
end

# A scheduled task already has a thread but still accepts the setter.
function t102()
    t = @with depth => 6 Task(() -> depth[])
    schedule(t)
    t.scope = nothing
    (Threads.threadid(t), istaskstarted(t), fetch(t))
end

# A started task rejects the same setter, even while suspended.
function t103()
    t = @with depth => 5 Task(() -> (wait(); depth[]))
    schedule(t)
    yield()
    denied = try
        t.scope = nothing
        false
    catch e
        e isa ErrorException
    end
    (denied, fetch(schedule(t)))
end

matches_scope() = Core.getfield(current_task(), :scope) === Core.current_scope()
function t104()
    before = Core.current_scope()
    inside = @with depth => 8 (matches_scope(), depth[])
    (inside, matches_scope(), Core.current_scope() === before)
end

# Normal leave and unwinding must both restore the field.
function t105()
    @with depth => 4 begin
        try
            @with depth => 9 throw(:inner)
        catch e
            (matches_scope(), depth[], e === :inner)
        end
    end
end

function t106()
    try
        throw(:outer)
    catch
        t = Task(() -> depth[])
        t.scope = @with depth => 3 Core.current_scope()
        (fetch(schedule(t)), matches_scope(), depth[])
    end
end

# The suspended task exposes the scope of its innermost handler.
function t107()
    t = @async begin
        @with depth => 2 wait()
        depth[]
    end
    yield()
    inside = Core.getfield(t, :scope) !== nothing
    (inside, fetch(schedule(t)), Core.getfield(t, :scope) === nothing)
end

function life(stick)
    t = Task(() -> (Threads.threadid(current_task()), Threads.threadid()))
    t.sticky = stick
    new = (Threads.threadid(t), istaskstarted(t))
    schedule(t)
    queued = (Threads.threadid(t), istaskstarted(t))
    (new, queued, fetch(t), Threads.threadid(t), istaskstarted(t), istaskdone(t))
end
t108() = life(true)
t109() = life(false)

function failure(stick)
    t = Task(() -> throw(:failed))
    t.sticky = stick
    try
        wait(schedule(t))
    catch e
        return (e isa TaskFailedException, istaskfailed(t), istaskstarted(t), Threads.threadid(t))
    end
end
t110() = failure(true)
t111() = failure(false)

function parked(stick)
    t = Task(() -> (wait(); Threads.threadid(current_task())))
    t.sticky = stick
    schedule(t)
    yield()
    idle = (Threads.threadid(t), istaskstarted(t), istaskdone(t))
    (idle, fetch(schedule(t)), Threads.threadid(t))
end
t112() = parked(true)
t113() = parked(false)

# A direct switch exercises the runtime check that yieldto bypasses.
function t114()
    t = @async 1
    wait(t)
    fetch(@async begin
        x = yieldto(t, 17)
        Base.set_next_task(t)
        try
            ccall(:jl_switch, Cvoid, ())
            (x, false)
        catch e
            (x, e isa ErrorException)
        end
    end)
end

function t115()
    fetch(Threads.@spawn begin
        t = current_task()
        (yieldto(t, 23), Threads.threadid(t), t === current_task())
    end)
end

# The waiter runs first. Completing the target wakes it via donenotify.
function t116()
    target = Task(() -> 31)
    waiter = @async fetch(target) + 1
    yield()
    waiting = istaskstarted(waiter) && !istaskdone(waiter)
    yield(target)
    (waiting, fetch(waiter), fetch(target))
end
