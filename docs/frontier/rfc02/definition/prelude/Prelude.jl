# What rc1's C code does with calls back into Julia, written in Julia. A primitive that has to call a function and then go on can't be one
# move of the definition: it calls one of these instead, and this is ordinary code, with frames of its own.
# `test.jl` compares each with the original, where rc1 has one that can be called.
module Prelude

# Core._apply_iterate, when an argument is not a tuple, a NamedTuple or a SimpleVector (those the definition splices by itself)
function splat(iterate, f, args...)
    all = Core.svec()
    i = 1
    while i <= Core.nfields(args)
        a = Core.getfield(args, i)
        if a isa Core.Tuple || a isa Core.NamedTuple || a isa Core.SimpleVector
            all = Core._apply_iterate(iterate, Core.svec, all, a)
        elseif a isa Core.GenericMemory || a isa Core.Array       # rc1 reads these without `iterate`
            j = 1
            while j <= length(a)
                all = Core._apply_iterate(iterate, Core.svec, all, (a[j],))
                j += 1
            end
        else
            next = iterate(a)
            while next !== nothing
                all = Core._apply_iterate(iterate, Core.svec, all, (Core.getfield(next, 1),))
                next = iterate(a, Core.getfield(next, 2))
            end
        end
        i += 1
    end
    return Core._apply_iterate(iterate, f, all)
end

# modifyfield!, modifyglobal! and memoryrefmodify!: read, call, and write if nothing has changed meanwhile
function modify_field(x, name, op, v, order)
    old = Core.getfield(x, name, order)
    while true
        new = op(old, v)
        r = Core.replacefield!(x, name, old, new, order, order)
        Core.getfield(r, 2) && return Pair{Any, Any}(old, new)
        old = Core.getfield(r, 1)
    end
end

function modify_memory(ref, op, v, order, boundscheck)
    old = Core.memoryrefget(ref, order, boundscheck)
    while true
        new = op(old, v)
        r = Core.memoryrefreplace!(ref, old, new, order, order, boundscheck)
        Core.getfield(r, 2) && return Pair{Any, Any}(old, new)
        old = Core.getfield(r, 1)
    end
end

function modify_global(m, name, op, v)
    old = Core.getglobal(m, name)
    while true
        new = op(old, v)
        r = Core.replaceglobal!(m, name, old, new)
        Core.getfield(r, 2) && return Pair{Any, Any}(old, new)
        old = Core.getfield(r, 1)
    end
end

function modify_pointer(p, op, v, order)
    old = Core.Intrinsics.atomic_pointerref(p, :sequentially_consistent)
    while true
        new = op(old, v)
        r = Core.Intrinsics.atomic_pointerreplace(p, old, new, :sequentially_consistent, :sequentially_consistent)
        Core.getfield(r, 2) && return Pair{Any, Any}(old, new)
        old = Core.getfield(r, 1)
    end
end

# A task from its first move to its last: call its function, keep the result, and let `Base` wake whoever waits for it. `Base`'s hook then
# runs something else for ever, so this never comes back.
function start_task(t::Task)
    failed = t._isexception         # scheduled with an error, before it ever ran
    result = t.result
    if !failed
        try
            result = Core.isdefined(t, :invoked) ? Core.invoke(t.code, Core.getfield(t, :invoked)) : t.code()
        catch e
            failed = true
            result = e
        end
    end
    Core.setfield!(t, :_isexception, failed)
    Core.setfield!(t, :result, result)
    Core.setfield!(t, :_state, failed ? 0x02 : 0x01, :release)
    try
        Core.invokelatest(Base.task_done_hook, t)
    catch e
        Core.println(Core.stderr, "fatal: error thrown and no exception handler available.")
    end
    leave(Int32(1))
end

# jl_task_get_next: ask Base's queue for a task, and if there is none, let the world do something
function next_task(try_pop, queue, is_empty)
    while true
        t = try_pop(queue)
        t === nothing || return t::Task
        wait_for_event()
    end
end

# jl_exit: Base's own hooks first, then every finalizer that is left, the newest first
function exit_program(code::Int32)
    try
        Core.invokelatest(Base._atexit, code)
    catch e
        Core.println(Core.stderr, "\natexit hook threw an error: ", e)
    end
    run_finalizers(e -> true)
    leave(code)
end

# Finalizers: one list for the program, the newest first, as in rc1 with one thread. The definition itself never collects anything, so
# they run when a program asks (`finalize`) and at the end. The world may also say that nothing can reach an entry's object any more
# (`on_event`): an engine that collects says it exactly when it's so.
mutable struct Entry
    f::Any
    x::Any
    next::Any      # the next older entry, or nothing
end
mutable struct Finalizers
    first::Any
end
const FINALIZERS = Finalizers(nothing)

add_finalizer(f, x) = (FINALIZERS.first = Entry(f, x, FINALIZERS.first); nothing)

# take the newest entry that passes out of the list
function take_finalizer(passes)
    before = nothing
    e = FINALIZERS.first
    while e !== nothing
        if passes(e)
            before === nothing ? (FINALIZERS.first = e.next) : (before.next = e.next)
            return e
        end
        before = e
        e = e.next
    end
    return nothing
end

function run_finalizers(passes)
    while true
        e = take_finalizer(passes)
        e === nothing && return nothing
        try
            e.f(e.x)
        catch err
            Core.println(Core.stderr, "error in running finalizer: ", err)
        end
    end
end

finalize_object(x) = run_finalizers(e -> e.x === x)

# A generated function: its generator is Julia code that gets the types of the arguments and gives a CodeInfo. Then that code runs with the
# arguments themselves
function generated(generator, world, source, statics, args)
    types = Core.svec()
    i = 1
    while i <= Core._svec_len(args)
        types = Core._apply_iterate(Base.iterate, Core.svec, types, (Core.Typeof(Core._svec_ref(args, i)),))
        i += 1
    end
    return run_code(Core._apply_iterate(Base.iterate, generator, Core.svec(world, source), statics, types), statics, args)
end

# `quote ... end` without a `\$`: each time it runs, a copy that nobody else has
function copy_ast(x)
    x isa Expr || return x
    e = Core._expr(x.head)
    for a in x.args
        push!(e.args, copy_ast(a))
    end
    return e
end

# gensym(): "##", what the program asked for, and a count
mutable struct Counter
    n::Int
end
const GENSYMS = Counter(0)
function gensym(tag::String)
    GENSYMS.n += 1
    n = Base.string(GENSYMS.n)
    return tag == "" ? Symbol("##" * n) : Symbol("##" * tag * "#" * n)
end

# Three things that Julia has no name for. The definition has a row for each, as for any other C function.
wait_for_event() = ccall(:verne_event, Int, ())
leave(code) = ccall(:verne_exit, Union{}, (Int32,), code)
run_code(code, statics, args) = ccall(:verne_run_code, Any, (Any, Any, Any), code, statics, args)

end
