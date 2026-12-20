# Operations of lower's driver, for oracle.jl: Julia 1.13's scope resolution of one top-level
# expression, in a file run non-interactively (#334).

using Logging

const NAMES = ["x", "y", "z", "i"]

text_of(t) = iszero(t) ? "" : String(UInt8.(reverse(digits(t, base = 256))))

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
    a = match(r"^syntax: variable \"(.*)\" declared both local and global$", msg)
    a !== nothing && return "both:" * a.captures[1]
    b = match(r"^syntax: `global (.*)`: .* is a local variable in its enclosing scope$", msg)
    b !== nothing && return "enclosing:" * b.captures[1]
    "other"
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
    err = "-"
    g = Grab(String[])
    with_logger(g) do
        try
            include_string(module_with(known), src, "case.jl")
        catch e
            e = e isa LoadError ? e.error : e
            if e isa ErrorException && startswith(e.msg, "syntax:")
                err = error_code(e.msg)
            end
        end
    end
    err == "-" || return "L: W: E:" * err
    warns = sort([match(r"`([^`]*)`", w).captures[1] for w in g.msgs if occursin("soft scope is ambiguous", w)])
    slots = String[]
    if err == "-"
        ci = Meta.lower(module_with(known), ex)
        if ci isa Expr && ci.head == :thunk
            # A local renamed for a conflict with an enclosing name is `#k#x`; other `#` names and
            # unnamed slots are lowering's own temporaries.
            named = String[]
            for s in ci.args[1].slotnames
                n = string(s)
                r = match(r"^#\d+#(.+)$", n)
                if r !== nothing
                    push!(named, r.captures[1])
                elseif !startswith(n, "#") && n != ""
                    push!(named, n)
                end
            end
            slots = sort(named)
        end
    end
    "L:" * join(slots, ",") * " W:" * join(warns, ",") * " E:" * err
end

const OPS = Dict(
    "scopes" => scopes,
)
