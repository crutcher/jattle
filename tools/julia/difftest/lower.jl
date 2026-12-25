# Operations of lower's driver, for oracle.jl: Julia's scope resolution of one top-level expression,
# in a file run non-interactively (#334); JuliaLowering's, from 1.14 (#366). And a program run, as
# eval's `run` (programs.jl): lowering's runs must give what Julia gives (#335).

using Logging

const NAMES = ["x", "y", "z", "i"]

include(joinpath(@__DIR__, "programs.jl"))

# Lowering's warnings, as `julia file.jl` would print them.
struct Grab <: AbstractLogger
    msgs::Vector{String}
end
Logging.min_enabled_level(::Grab) = Logging.Warn
Logging.shouldlog(::Grab, args...) = true
Logging.handle_message(g::Grab, level, msg, args...; kw...) = push!(g.msgs, string(msg))
Logging.catch_exceptions(::Grab) = false

function module_with(known)
    m = Module()
    for (k, n) in enumerate(NAMES)
        (known >> (k - 1)) & 1 == 1 && Core.eval(m, :($(Symbol(n)) = 0))
    end
    m
end

function error_code(msg)
    # JuliaLowering's (1.14): a `local` and a `global` of one name in one scope, by the later one's kind.
    a = match(r"^syntax: (global|local) variable name `([^`]*)` conflicts with an existing (?:local|global) variable from the same scope", msg)
    a !== nothing && return a.captures[1] * ":" * a.captures[2]
    # A destructuring from a tuple literal of fewer elements (#378).
    startswith(msg, "syntax: more variables on left hand side than right hand") && return "short"
    # A call's keyword name repeated (#397).
    startswith(msg, "syntax: repeated keyword argument name") && return "repeated"
    # `&x`, address-of outside `ccall` (#405), which JuliaLowering finds before the statement's others.
    startswith(msg, "syntax: invalid syntax: unknown form `&`") && return "invalid"
    # `for outer x` with no local `x` outside (#338).
    startswith(msg, "syntax: `outer` annotations must match with a local variable") && return "outer"
    "other"
end

# One top-level expression, `src` parsed as `ex`, lowered as `julia case.jl` lowers it, with the globals in
# `known` defined: Julia's `syntax:` error (or nothing), its warnings, and the lowered code (nothing after
# an error). `scopes` and lower_probe.jl's `probe` both ask through here, so that they answer by one path.
function lowering(known, src, ex)
    err = nothing
    g = Grab(String[])
    with_logger(g) do
        try
            include_string(module_with(known), src, "case.jl")
        catch e
            e = e isa LoadError ? e.error : e
            if e isa ErrorException && startswith(e.msg, "syntax:")
                err = e.msg
            end
        end
    end
    code = err === nothing ? Meta.lower(module_with(known), ex) : nothing
    (; err, warnings = g.msgs, code)
end

# `L:` the TLE's locals (its slots, but the temporaries), `W:` the names it warns about, `E:` its
# lowering error: each sorted. Errors when it runs don't matter here.
function scopes(known, t)
    src = text_of(t)
    ex = try
        Meta.parse(src; raise = true)
    catch e
        return "error"
    end
    low = lowering(known, src, ex)
    low.err === nothing || return "L: W: E:" * error_code(low.err)
    warns = sort([match(r"`([^`]*)`", w).captures[1] for w in low.warnings if occursin("soft scope is ambiguous", w)])
    slots = String[]
    ci = low.code
    if ci isa Expr && ci.head == :thunk
        # JuliaLowering's own temporaries are unnamed or named `tmp` (the generator never uses
        # that name); 1.13's flisp named them `#...` and renamed a conflicting local `#k#x`.
        named = String[]
        for s in ci.args[1].slotnames
            n = string(s)
            r = match(r"^#\d+#(.+)$", n)
            if r !== nothing
                push!(named, r.captures[1])
            elseif !startswith(n, "#") && n != "" && n != "tmp"
                push!(named, n)
            end
        end
        slots = sort(named)
    end
    "L:" * join(slots, ",") * " W:" * join(warns, ",") * " E:-"
end

# ---- `ir`: each top-level statement's lowered code, for tools/python/ir_parity.py (#368), written by
# irshow.jl's printer, which ir's difftest checks against ir's own (#1905).

include(joinpath(@__DIR__, "irshow.jl"))

# Each top-level statement lowered with `Meta.lower` in the program's module, then run, as `include`
# runs it: `top` and its code. A lowering error is `error`, and it stops at that or an exception. What
# lowers to no thunk (a literal, a name) is written as code that returns it. In hex.
function ir(t)
    m = Module()
    Core.eval(m, :(println(xs...) = nothing))
    Core.eval(m, :(print(xs...) = nothing))
    top = try
        Meta.parseall(text_of(t))
    catch
        return "error"
    end
    stmts = Any[]
    flat(x) = x isa Expr && x.head === :toplevel ? foreach(flat, x.args) : x isa LineNumberNode || push!(stmts, x)
    flat(top)
    io = IOBuffer()
    with_logger(NullLogger()) do
        ir_stmts(io, stmts, m)
    end
    bytes2hex(take!(io))
end

# `ir`'s statements, each lowered, written to `io` and run, with lowering's warnings silenced.
function ir_stmts(io, stmts, m)
    for ex in stmts
        if ex isa Expr && ex.head in (:error, :incomplete)
            println(io, "error")
            break
        end
        lw = try
            Meta.lower(m, ex)
        catch
            println(io, "error")
            break
        end
        if lw isa Expr && lw.head in (:error, :incomplete)
            println(io, "error")
            break
        end
        println(io, "top")
        if lw isa Expr && lw.head === :thunk
            ir_code(io, lw.args[1], m)
        else
            println(io, "slots ")
            println(io, "return ", ir_operand(lw isa Symbol ? GlobalRef(m, lw) : lw, m))
        end
        try
            Core.eval(m, ex)
        catch
            break
        end
    end
end

const OPS = Dict(
    "scopes" => scopes,
    "run" => run,
    # Programs that ask about types (#740): run as any program.
    "types" => run,
    # The machine's run (#921): Verne runs it by its other evaluator; Julia, as any program.
    "mrun" => run,
    # Not one of difftest.py's operations: tools/python/ir_parity.py's (#368).
    "ir" => ir,
)
