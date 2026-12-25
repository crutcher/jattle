# Operations of ir's driver (crates/verne/ir/driver) for oracle.jl (#1905): Julia's own lowered code,
# checked against `ir`'s model of it. A program's codes are each top-level statement's `CodeInfo`, lowered
# by `Meta.lower` in the module the statements before it left (then run, as `include` runs it), and the
# method bodies each defines, in the order irshow.jl's `ir_code` writes them. Each code's definitions
# are first written as `ir`'s (`definitions`, #1909).
#
#   code t    each code as `ir`'s `Show` writes it (irshow.jl), after `code ok`; `code refused` for one
#             with a form `ir` has no model of (`modeled`); `error` where lowering stops. In hex.
#   xcode t   the same: the driver takes its codes through xir and back (`embed`, `erase`) first.
#   wire t    the codes in the driver's input form (`wire_code`), which tools/python/difftest.py puts in
#             place of the program before the driver reads a `code` or `xcode` case.
#
# Julia's code is well formed by its own lowering, so every modeled code is `ok`: the driver answers
# `ill` where `ir.well_formed` refuses it, which is a difference.

using Logging

include(joinpath(@__DIR__, "irshow.jl"))

# ---- The codes of a program

# A code as a tuple of its statements, with its definitions as `ir`'s (`definitions`, below), slot names,
# argument count and whether the last argument is a vararg.
code_parts(c::Core.CodeInfo, m) = (definitions(c.code, m), c.slotnames, Int(c.nargs), c.isva)

# `c`'s parts, then each body its statements define, depth first, as `ir_code` orders them.
function push_code!(cs, c::Core.CodeInfo, m)
    push!(cs, code_parts(c, m))
    for s in c.code
        s isa Expr && foreach(b -> push_code!(cs, b, m), [a for a in s.args if a isa Core.CodeInfo])
    end
end

# The program's codes, whether lowering stopped with an error, and its module; `nothing` if it doesn't
# parse.
function codes_of(t)
    m = Module()
    Core.eval(m, :(println(xs...) = nothing))
    Core.eval(m, :(print(xs...) = nothing))
    top = try
        Meta.parseall(text_of(t))
    catch
        return nothing
    end
    stmts = Any[]
    flat(x) = x isa Expr && x.head === :toplevel ? foreach(flat, x.args) : x isa LineNumberNode || push!(stmts, x)
    flat(top)
    cs = Any[]
    err = false
    with_logger(NullLogger()) do
        for ex in stmts
            if ex isa Expr && ex.head in (:error, :incomplete)
                err = true
                break
            end
            lw = try
                Meta.lower(m, ex)
            catch
                err = true
                break
            end
            if lw isa Expr && lw.head in (:error, :incomplete)
                err = true
                break
            end
            # What lowers to no thunk (a literal, a name) has no `CodeInfo` to read.
            lw isa Expr && lw.head === :thunk && push_code!(cs, lw.args[1], m)
            try
                Core.eval(m, ex)
            catch
                break
            end
        end
    end
    (cs, err, m)
end

# ---- Definitions (#1909)
#
# Julia lowers a definition to a run of calls that take the module, a line or a `CodeInfo` as operands, which
# `ir` has no operands for; `ir` has one statement for each run (irshow.jl). `definitions` puts that statement
# in place of the run, and renumbers the SSA values and jumps of what is left. It is a stated relation, not
# an identity: these runs, and nothing else, are rewritten.
#
#   method      `%a = Main.f; %b = Core.TypeEqOf(%a); %s = Core.svec(%b, T…); %e = Core.svec();
#               %l = <line>; %g = Core.svec(%s, %e, %l); Core.define_method(Main, Main.f, %g, body)`
#               is `define_method f(T…) body #k`, `k` counting the code's bodies from 0. A last type
#               `Core.apply_type(Core.Vararg, T)` is `T` (the body says it is a vararg). With `nothing` for
#               `Main.f`, a closure's method: no `TypeEqOf`, and `svec`'s first operand is the first type.
#               A method with static parameters (`where`) has a non-empty `%e` and isn't rewritten.
#   function    `Core.define_method(Main, :f)` is `declare_function f`; and `function f end`'s
#               `Core.declare_global(Main, :f, false); latestworld` before it are left out.
#   abstract    `Core.declare_global(Main, :A, false); latestworld; %p = Core.svec(); %t = Core._abstracttype(
#               Main, :A, %p); _k = %t; …; Core._setsuper!(%t, S); Core._typebody!(_k)`, then the check that
#               an equivalent `A` isn't defined already, ending `Core.declare_const(Main, :A, %t); latestworld`,
#               is `declare_type A <: S`. What computes `S` (the `…`) stays.
#   struct      `Core.declare_global(Main, :P, false); latestworld; _k = Core.TypeVar(:P)`, then the
#               `svec`s of its (empty) parameters, field names, (empty) third part and field types, the
#               7-operand `svec` of its description, and the `Core.resolve_typegroup` that ends
#               `Core.declare_const(Main, :P, …); latestworld`, are `declare_struct P <: S {fields}(T…);
#               latestworld`. What computes `S` and `T…` stays. `ir` has no lines, so the line operand of
#               the `Base._defaultctors(%P, <line>)` that follows is left out, with its statement.
#   closure     `JuliaLowering.eval_closure_type(Main, :T, %a, %b, %c)` of a closure that captures nothing
#               (`%a`, `%b` and `%c` each `Core.svec()`) is `declare_struct T <: Core.Function {}()`. One that
#               captures has type parameters, which `ir`'s `declare_struct` doesn't have yet.
#   global      `%t = Core.get_binding_type(Main, :x); _k = v; Core.isa(_k, %t); goto #d if not …; goto #e;
#               d: _k = Base.convert(%t, _k); e: _k; Core.setglobal!(Main, :x, %e)` is `Main.x = v`: `ir`'s
#               assignment to a global converts to the binding's type itself.
#   declaration `Core.declare_global(Main, :x, b); latestworld` is left out: `ir` has no declarations of
#               globals, and its definitions and assignments declare what they define.
#
# These are the statements verne's lowering writes for the same definitions (crates/verne/lower), so
# `definitions` is also what tools/python/ir_parity.py would apply to compare definitions.
#
# A jump to a statement left out lands on the next one kept. If a kept statement uses the value of one
# left out, the code is left as Julia wrote it, which `modeled` refuses; so is a run that doesn't match.

gref(x, mod, name) = x isa GlobalRef && x.mod === mod && x.name === name
iscall(s, mod, name) = s isa Expr && s.head === :call && !isempty(s.args) && gref(s.args[1], mod, name)
callargs(s) = s.args[2:end]
qsym(x) = x isa QuoteNode ? x.value : x
ssaid(x) = x isa Core.SSAValue ? x.id : 0
isline(s) = s isa QuoteNode && s.value isa LineNumberNode
emptysvec(s) = iscall(s, Core, :svec) && length(s.args) == 1

# The statement an operand names, and its index; `nothing` if it isn't an SSA value of an earlier one.
function named(code, x, before)
    j = ssaid(x)
    1 <= j < before ? (j, code[j]) : nothing
end

# A method's `define_method` at `i`: the statements it stands for, and its `ir` form; `nothing` if not one.
function method_run(code, i, m, k)
    s = code[i]
    iscall(s, Core, :define_method) && length(s.args) == 5 && s.args[2] === m && s.args[5] isa Core.CodeInfo || return nothing
    f = s.args[3]
    f === nothing || (f isa GlobalRef && f.mod === m) || return nothing
    g = named(code, s.args[4], i)
    g !== nothing && iscall(g[2], Core, :svec) && length(g[2].args) == 4 || return nothing
    sig, e, l = named(code, g[2].args[2], i), named(code, g[2].args[3], i), named(code, g[2].args[4], i)
    (sig === nothing || e === nothing || l === nothing) && return nothing
    iscall(sig[2], Core, :svec) && length(sig[2].args) >= 2 && emptysvec(e[2]) && isline(l[2]) || return nothing
    gone = [g[1], sig[1], e[1], l[1]]
    ts = Any[callargs(sig[2])...]
    if f !== nothing
        b = named(code, ts[1], i)
        b !== nothing && (iscall(b[2], Core, :TypeEqOf) || iscall(b[2], Core, :Typeof)) && length(b[2].args) == 2 || return nothing
        a = named(code, b[2].args[2], i)
        a !== nothing && a[2] == f || return nothing
        append!(gone, [b[1], a[1]])
        popfirst!(ts)
    end
    if !isempty(ts)
        v = named(code, ts[end], i)
        if v !== nothing && iscall(v[2], Core, :apply_type) && length(v[2].args) == 3 && gref(v[2].args[2], Core, :Vararg)
            push!(gone, v[1])
            ts[end] = v[2].args[3]
        end
    end
    (gone, IrDefineMethod(f === nothing ? Symbol("") : f.name, ts, k))
end

# `Core.declare_global(Main, :x, b); latestworld` at `i` and `i + 1`, for `x` if it isn't `nothing`, and for
# `b` false if `weak`.
declares(code, i, m, x, weak = true) = i >= 1 && i + 1 <= length(code) && iscall(code[i], Core, :declare_global) &&
    length(code[i].args) == 4 && code[i].args[2] === m && qsym(code[i].args[3]) isa Symbol &&
    (x === nothing || qsym(code[i].args[3]) === x) && (weak ? code[i].args[4] === false : code[i].args[4] isa Bool) &&
    code[i + 1] isa Expr && code[i + 1].head === :latestworld

# An assignment to a global's `Core.get_binding_type` at `i`: the statements, its `ir` form, and where it
# puts it.
function global_run(code, i, m)
    s = code[i]
    iscall(s, Core, :get_binding_type) && length(s.args) == 3 && s.args[2] === m && qsym(s.args[3]) isa Symbol || return nothing
    x = qsym(s.args[3])
    i + 7 <= length(code) || return nothing
    c, b = code, Core.SSAValue(i)
    k = c[i + 1] isa Expr && c[i + 1].head === :(=) && c[i + 1].args[1] isa Core.SlotNumber ? c[i + 1].args[1] : nothing
    k === nothing && return nothing
    v = c[i + 1].args[2]
    ok = iscall(c[i + 2], Core, :isa) && argsare(c[i + 2], k, b) &&
        c[i + 3] == Core.GotoIfNot(Core.SSAValue(i + 2), i + 5) &&
        c[i + 4] == Core.GotoNode(i + 6) &&
        c[i + 5] == Expr(:(=), k, Expr(:call, GlobalRef(Base, :convert), b, k)) &&
        c[i + 6] == k &&
        iscall(c[i + 7], Core, :setglobal!) && argsare(c[i + 7], m, x, Core.SSAValue(i + 6))
    ok || return nothing
    (collect(i:(i + 6)), i + 7, Expr(:(=), GlobalRef(m, x), v))
end

# A closure's type with nothing captured, at `i`: its `ir` form, and the `svec`s it stands for.
function closure_run(code, i, m)
    s = code[i]
    s isa Expr && s.head === :call && length(s.args) == 6 && s.args[1] isa Function &&
        nameof(s.args[1]) === :eval_closure_type && s.args[2] === m && qsym(s.args[3]) isa Symbol || return nothing
    vs = [named(code, s.args[q], i) for q in 4:6]
    all(v -> v !== nothing && emptysvec(v[2]), vs) || return nothing
    ([v[1] for v in vs], IrDeclareStruct(qsym(s.args[3]), GlobalRef(Core, :Function), false, Symbol[], Any[]))
end

# Whether `s` is `_k = x`, for a slot `_k`; the slot.
slotset(s, x) = s isa Expr && s.head === :(=) && s.args[1] isa Core.SlotNumber && s.args[2] == x ? s.args[1] : nothing

# Whether call `s`'s arguments are `xs`, a quoted symbol and a symbol alike.
argsare(s, xs...) = length(s.args) == length(xs) + 1 && all(qsym(a) == qsym(x) for (a, x) in zip(s.args[2:end], xs))

islw(s) = s isa Expr && s.head === :latestworld && isempty(s.args)

# An abstract type's `_abstracttype` at `i`: the statements, its `ir` form, and where it puts it.
function abstract_run(code, i, m)
    s = code[i]
    iscall(s, Core, :_abstracttype) && length(s.args) == 4 && s.args[2] === m || return nothing
    A = qsym(s.args[3])
    A isa Symbol && declares(code, i - 3, m, A) && emptysvec(code[i - 1]) && ssaid(s.args[4]) == i - 1 || return nothing
    t = Core.SSAValue(i)
    i + 1 <= length(code) || return nothing
    k = slotset(code[i + 1], t)
    k === nothing && return nothing
    # The supertype's statements are kept, up to `_setsuper!(%t, S)`.
    j = i + 2
    while j <= length(code) && !iscall(code[j], Core, :_setsuper!)
        j += 1
    end
    j + 9 <= length(code) || return nothing
    sup = code[j]
    length(sup.args) == 3 && sup.args[2] == t || return nothing
    S = sup.args[3]
    c = code
    ok = iscall(c[j + 1], Core, :_typebody!) && length(c[j + 1].args) == 2 && c[j + 1].args[2] == k &&
        iscall(c[j + 2], Core, :isdefinedglobal) && argsare(c[j + 2], m, A, false) &&
        c[j + 3] == Core.GotoIfNot(Core.SSAValue(j + 2), j + 8) &&
        gref(c[j + 4], m, A) &&
        iscall(c[j + 5], Core, :_equiv_typedef) && argsare(c[j + 5], Core.SSAValue(j + 4), t) &&
        c[j + 6] == Core.GotoIfNot(Core.SSAValue(j + 5), j + 8) &&
        c[j + 7] == Core.GotoNode(j + 10) &&
        iscall(c[j + 8], Core, :declare_const) && argsare(c[j + 8], m, A, t) &&
        islw(c[j + 9])
    ok || return nothing
    gone = [i - 3, i - 2, i - 1, i, i + 1, (j + 1):(j + 9)...]
    (gone, j, IrDeclareType(A, S))
end

# A struct's `_k = Core.TypeVar(:P)` at `i`: the statements, its `ir` form, and where it puts it.
function struct_run(code, i, m)
    s = code[i]
    s isa Expr && s.head === :(=) && s.args[1] isa Core.SlotNumber && iscall(s.args[2], Core, :TypeVar) &&
        length(s.args[2].args) == 2 || return nothing
    P = qsym(s.args[2].args[2])
    P isa Symbol && declares(code, i - 2, m, P) || return nothing
    t = s.args[1]
    j = i + 1
    while j <= length(code) && !(iscall(code[j], Core, :svec) && length(code[j].args) == 8)
        j += 1
    end
    j + 16 <= length(code) || return nothing
    d = callargs(code[j])
    ps, ns, xs, ts = (named(code, d[q], j) for q in (1, 2, 3, 7))
    (ps === nothing || ns === nothing || xs === nothing || ts === nothing) && return nothing
    emptysvec(ps[2]) && emptysvec(xs[2]) && iscall(ns[2], Core, :svec) && iscall(ts[2], Core, :svec) || return nothing
    fields = [qsym(x) for x in callargs(ns[2])]
    all(x -> x isa Symbol, fields) && d[4] isa Bool && d[5] === length(fields) && length(ts[2].args) == length(fields) + 1 || return nothing
    c = code
    o = c[j + 4] isa Expr && c[j + 4].head === :(=) ? c[j + 4].args[1] : nothing
    ok = o isa Core.SlotNumber &&
        iscall(c[j + 1], Core, :isdefinedglobal) && argsare(c[j + 1], m, P, false) &&
        c[j + 2] == Core.GotoIfNot(Core.SSAValue(j + 1), j + 6) &&
        gref(c[j + 3], m, P) &&
        c[j + 4] == Expr(:(=), o, Core.SSAValue(j + 3)) &&
        c[j + 5] == Core.GotoNode(j + 7) &&
        c[j + 6] == Expr(:(=), o, nothing) &&
        c[j + 7] == o && c[j + 8] == t &&
        c[j + 9] == Expr(:call, GlobalRef(Core, :svec), Core.SSAValue(j + 8)) &&
        c[j + 10] == Expr(:call, GlobalRef(Core, :svec), Core.SSAValue(j)) &&
        c[j + 11] == Expr(:call, GlobalRef(Core, :svec), Core.SSAValue(j + 7)) &&
        iscall(c[j + 12], Core, :resolve_typegroup) &&
        argsare(c[j + 12], m, Core.SSAValue(j + 9), Core.SSAValue(j + 10), Core.SSAValue(j + 11)) &&
        c[j + 13] == Expr(:(=), t, Expr(:call, GlobalRef(Core, :getfield), Core.SSAValue(j + 12), 1)) &&
        c[j + 14] == t &&
        iscall(c[j + 15], Core, :declare_const) && argsare(c[j + 15], m, P, Core.SSAValue(j + 14)) &&
        islw(c[j + 16])
    ok || return nothing
    gone = [i - 2, i - 1, i, ps[1], ns[1], xs[1], ts[1], j, (j + 1):(j + 14)...]
    (gone, j + 15, IrDeclareStruct(P, d[6], d[4], fields, Any[callargs(ts[2])...]))
end

# What `renum` gives for an operand that names a statement left out.
struct Gone end

# Where a jump to statement `l` lands once statements are left out: the first kept one from `l` on, or 0.
function landing(l, new)
    j = findfirst(!=(0), @view new[l:end])
    j === nothing ? 0 : new[l + j - 1]
end

# Renumbers `x`'s SSA values and jump targets by `new` (0 for a statement left out); `Gone()` if `x` uses
# the value of one left out. A jump to one left out lands on the statement kept after it: the runs left
# out are the starts of definitions (a declaration, say), never something a jump skips into.
renum(x, new) = x
renum(x::Core.SSAValue, new) = new[x.id] == 0 ? Gone() : Core.SSAValue(new[x.id])
renum(x::Core.GotoNode, new) = landing(x.label, new) == 0 ? Gone() : Core.GotoNode(landing(x.label, new))
function renum(x::Core.GotoIfNot, new)
    c = renum(x.cond, new)
    c isa Gone || landing(x.dest, new) == 0 ? Gone() : Core.GotoIfNot(c, landing(x.dest, new))
end
function renum(x::Core.ReturnNode, new)
    isdefined(x, :val) || return x
    v = renum(x.val, new)
    v isa Gone ? v : Core.ReturnNode(v)
end
function renum_all(xs, new)
    ys = Any[renum(x, new) for x in xs]
    any(y -> y isa Gone, ys) ? Gone() : ys
end
function renum(x::Expr, new)
    ys = renum_all(x.args, new)
    ys isa Gone ? ys : Expr(x.head, ys...)
end
function renum(x::IrDefineMethod, new)
    ts = renum_all(x.types, new)
    ts isa Gone ? ts : IrDefineMethod(x.name, ts, x.body)
end
function renum(x::IrDeclareType, new)
    s = renum(x.super, new)
    s isa Gone ? s : IrDeclareType(x.name, s)
end
function renum(x::IrDeclareStruct, new)
    ts, s = renum_all(x.types, new), renum(x.super, new)
    ts isa Gone || s isa Gone ? Gone() : IrDeclareStruct(x.name, s, x.mutable, x.fields, ts)
end

# `code` with its definitions' runs as `ir`'s statements; `code` itself if it has none, or one can't be.
function definitions(code, m)
    n = length(code)
    gone = falses(n)
    put = Dict{Int, Any}()
    bodies = 0
    for i in 1:n
        s = code[i]
        r = method_run(code, i, m, bodies)
        if r !== nothing
            gone[r[1]] .= true
            put[i] = r[2]
            bodies += 1
            continue
        end
        if iscall(s, Core, :define_method) && length(s.args) == 3 && s.args[2] === m && qsym(s.args[3]) isa Symbol
            put[i] = IrDeclareFunction(qsym(s.args[3]))
            continue
        end
        if declares(code, i, m, nothing, false)
            gone[[i, i + 1]] .= true
            continue
        end
        r = global_run(code, i, m)
        if r !== nothing
            gone[r[1]] .= true
            put[r[2]] = r[3]
            continue
        end
        r = closure_run(code, i, m)
        if r !== nothing
            gone[r[1]] .= true
            put[i] = r[2]
            continue
        end
        r = abstract_run(code, i, m)
        if r !== nothing
            gone[r[1]] .= true
            put[r[2]] = r[3]
            continue
        end
        r = struct_run(code, i, m)
        if r !== nothing
            gone[r[1]] .= true
            put[r[2]] = r[3]
            continue
        end
        # The line of a struct's default constructors.
        if iscall(s, Base, :_defaultctors) && length(s.args) == 3
            l = named(code, s.args[3], i)
            if l !== nothing && isline(l[2])
                gone[l[1]] = true
                put[i] = Expr(:call, s.args[1], s.args[2])
            end
        end
    end
    isempty(put) && !any(gone) && return code
    any(i -> gone[i], keys(put)) && return code
    new = zeros(Int, n)
    k = 0
    for i in 1:n
        gone[i] || (k += 1; new[i] = k)
    end
    out = Any[]
    for i in 1:n
        gone[i] && continue
        y = renum(get(put, i, code[i]), new)
        y isa Gone && return code
        push!(out, y)
    end
    out
end

# ---- What `ir` models

# A module `ir` names (`ir::Module`): the program's (`Main`), `Base` and `Core`.
mod_code(x::Module, m) = x === m ? "M" : x === Base ? "B" : x === Core ? "C" : nothing

# Whether `ir` has an operand for `x`: an SSA value, a slot or an argument, a global of a module it names,
# or a literal of a kind `base`'s `Value` holds (Int64, Float64, Bool, nothing, a symbol, a string, a
# character). A module, a line, a `CodeInfo` and an `Expr` aren't operands of `ir`'s.
op_ok(x, m) = x isa Core.SSAValue || x isa Core.SlotNumber || x isa Core.Argument ||
    (x isa GlobalRef && mod_code(x.mod, m) !== nothing) ||
    x isa Int64 || x isa Float64 || x isa Bool || x === nothing || x isa Symbol ||
    (x isa QuoteNode && x.value isa Symbol) || x isa String || x isa Char

ops_ok(xs, m) = all(a -> op_ok(a, m), xs)

# Whether `ir` has a statement for `s` (`ir::Stmt`): a call, an operand read, an assignment of either to a
# slot or a global, `goto`, `goto … if not`, `return` with or without a value, `newvar`, `isdefined` of a
# slot, `latestworld` and `new`; and the definitions `definitions` puts in place of Julia's runs.
stmt_ok(s::IrDeclareFunction, m) = true
stmt_ok(s::IrDefineMethod, m) = ops_ok(s.types, m)
stmt_ok(s::IrDeclareType, m) = op_ok(s.super, m)
stmt_ok(s::IrDeclareStruct, m) = op_ok(s.super, m) && ops_ok(s.types, m)
function stmt_ok(s, m)
    s isa Core.GotoNode && return true
    s isa Core.GotoIfNot && return op_ok(s.cond, m)
    s isa Core.ReturnNode && return !isdefined(s, :val) || op_ok(s.val, m)
    s isa Core.NewvarNode && return s.slot isa Core.SlotNumber
    s isa Expr || return op_ok(s, m)
    s.head === :call && return !isempty(s.args) && ops_ok(s.args, m)
    s.head === :new && return !isempty(s.args) && ops_ok(s.args, m)
    s.head === :latestworld && return isempty(s.args)
    s.head === :isdefined && return length(s.args) == 1 && s.args[1] isa Core.SlotNumber
    if s.head === :(=) && length(s.args) == 2
        l, r = s.args
        l isa Core.SlotNumber || (l isa GlobalRef && mod_code(l.mod, m) !== nothing) || return false
        r isa Expr && return r.head === :call && !isempty(r.args) && ops_ok(r.args, m)
        return op_ok(r, m)
    end
    false
end

modeled(c, m) = all(s -> stmt_ok(s, m), c[1])

# ---- `code`: Julia's answer

function code(t)
    r = codes_of(t)
    r === nothing && return "error"
    cs, err, m = r
    io = IOBuffer()
    for c in cs
        if modeled(c, m)
            println(io, "code ok")
            foreach(s -> println(io, ir_stmt(s, m)), c[1])
        else
            println(io, "code refused")
        end
    end
    err && println(io, "error")
    b = take!(io)
    isempty(b) ? "empty" : bytes2hex(b)
end

# ---- `wire`: the driver's input
#
#   code  := `C` nargs isva nslots name… nstmts stmt…   |  `R` (a code `ir` doesn't model)
#   stmt  := `call` n op…  | `atom` op  | `set` target rhs  | `goto` k  | `gin` op k  | `ret` op  | `unr`
#            | `newvar` k  | `isdef` k  | `lw`  | `new` n op…  | `dfn` name  | `dm` name n op… k
#            | `dt` name op  | `ds` name op mut n name… n op…   (`ir`'s definitions; mut is 0 or 1)
#   target := `s` k  | `g` mod name          rhs := `call` n op…  | `atom` op
#   op    := `s` k  | `v` k  | `g` mod name  | `i` w  | `f` w  | `b0`  | `b1`  | `n`  | `q` name  | `t` bytes
#            | `c` w
#   mod   := `M`  | `B`  | `C`
#
# Numbers are in hex; a name and a string's bytes are `.` then their bytes in hex; and `E` after the
# codes says lowering stopped with an error.

name_word(x) = "." * bytes2hex(codeunits(string(x)))
hexw(x) = string(x, base = 16)

wire_op(x::Core.SSAValue, m) = "v " * hexw(x.id)
wire_op(x::Core.SlotNumber, m) = "s " * hexw(x.id)
wire_op(x::Core.Argument, m) = "s " * hexw(x.n)
wire_op(x::GlobalRef, m) = "g " * mod_code(x.mod, m) * " " * name_word(x.name)
wire_op(x::Int64, m) = "i " * hexw(reinterpret(UInt64, x))
wire_op(x::Float64, m) = "f " * hexw(reinterpret(UInt64, x))
wire_op(x::Bool, m) = x ? "b1" : "b0"
wire_op(::Nothing, m) = "n"
wire_op(x::Symbol, m) = "q " * name_word(x)
wire_op(x::QuoteNode, m) = "q " * name_word(x.value)
wire_op(x::String, m) = "t " * name_word(x)
wire_op(x::Char, m) = "c " * hexw(reinterpret(UInt32, x))

wire_ops(head, xs, m) = join([head, hexw(length(xs)), [wire_op(a, m) for a in xs]...], " ")

wire_stmt(s::IrDeclareFunction, m) = "dfn " * name_word(s.name)
wire_stmt(s::IrDefineMethod, m) = wire_ops("dm " * name_word(s.name), s.types, m) * " " * hexw(s.body)
wire_stmt(s::IrDeclareType, m) = "dt " * name_word(s.name) * " " * wire_op(s.super, m)
wire_stmt(s::IrDeclareStruct, m) = join(["ds", name_word(s.name), wire_op(s.super, m), s.mutable ? "1" : "0",
    hexw(length(s.fields)), name_word.(s.fields)...], " ") * " " * wire_ops("", s.types, m)[2:end]

function wire_stmt(s, m)
    s isa Core.GotoNode && return "goto " * hexw(s.label)
    s isa Core.GotoIfNot && return "gin " * wire_op(s.cond, m) * " " * hexw(s.dest)
    s isa Core.ReturnNode && return isdefined(s, :val) ? "ret " * wire_op(s.val, m) : "unr"
    s isa Core.NewvarNode && return "newvar " * hexw(s.slot.id)
    s isa Expr || return "atom " * wire_op(s, m)
    s.head === :call && return wire_ops("call", s.args, m)
    s.head === :new && return wire_ops("new", s.args, m)
    s.head === :latestworld && return "lw"
    s.head === :isdefined && return "isdef " * hexw(s.args[1].id)
    l, r = s.args
    target = l isa Core.SlotNumber ? "s " * hexw(l.id) : "g " * mod_code(l.mod, m) * " " * name_word(l.name)
    rhs = r isa Expr ? wire_ops("call", r.args, m) : "atom " * wire_op(r, m)
    "set " * target * " " * rhs
end

function wire_code(c, m)
    modeled(c, m) || return "R"
    code, slots, nargs, isva = c
    join(["C", hexw(nargs), isva ? "1" : "0", hexw(length(slots)), name_word.(slots)...,
          hexw(length(code)), [wire_stmt(s, m) for s in code]...], " ")
end

function wire(t)
    r = codes_of(t)
    r === nothing && return "error"
    cs, err, m = r
    words = [wire_code(c, m) for c in cs]
    err && push!(words, "E")
    isempty(words) ? "empty" : bytes2hex(codeunits(join(words, " ")))
end

const OPS = Dict(
    "code" => code,
    "xcode" => code,
    "wire" => wire,
)
