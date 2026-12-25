# The trees Julia's own parser gives for the value lines of `structure` expectations (#1537), in the
# text that tools/typescript/lib/structure.ts's `dump` writes. `compare.ts structure-check` runs this on
# every `# compare: structure` program's expectation and holds the two equal, so the harness's reader of
# `show`'s output is checked against `Meta.parse`.
#
#     julia tools/julia/structure_trees.jl FILE...
#
# For each line of each FILE, a line: `FILE:LINE`, a tab, and the line's tree, or `-` for a line that
# isn't a value (the reader compares those as text). What a value is, is the reader's rule, restated
# here on Julia's syntax trees: numbers (with a sign), strings, characters, symbols, `true`, `false`,
# `nothing`, `missing`, `Inf` and `NaN` of each width, tuples and named tuples, pairs, vectors (typed or
# not), names, `A.b`, `A{...}`, and one call of a name.
#
# The check is that the reader is sound: every line it reads as a value has this tree. This side reads
# more spellings than `show` writes (`1e5`, `1_000`, `0b101`), which the reader leaves as text.

struct NotValue <: Exception end
no() = throw(NotValue())

hex(bytes) = isempty(bytes) ? "-" : join(string(b, base = 16, pad = 2) for b in bytes)
plain(name::AbstractString) = occursin(r"^[\p{L}_][\p{L}\p{N}_!]*$", name)
named(head, name::AbstractString) = "($head $(plain(name) ? name : "#" * hex(codeunits(name))))"

float_leaf(x::Float64) = "(f64 $(string(reinterpret(UInt64, x), base = 16, pad = 16)))"
float_leaf(x::Float32) = "(f32 $(string(reinterpret(UInt32, x), base = 16, pad = 8)))"
float_leaf(x::Float16) = "(f16 $(string(reinterpret(UInt16, x), base = 16, pad = 4)))"

const SPECIAL = Dict(:Inf => Inf, :NaN => NaN, :Inf32 => Inf32, :NaN32 => NaN32, :Inf16 => Inf16, :NaN16 => NaN16)

# A number, or nothing: a literal, `Inf` and `NaN` by name, and the literals too wide for a machine
# word, which the parser writes as a macro call on the digits.
function number(x)
    x isa Bool && return nothing
    x isa Union{Integer, AbstractFloat} && return x
    x isa Symbol && haskey(SPECIAL, x) && return SPECIAL[x]
    if x isa Expr && x.head === :macrocall && length(x.args) == 3 && x.args[3] isa String
        macro_name = x.args[1] isa GlobalRef ? x.args[1].name : x.args[1]
        macro_name === Symbol("@int128_str") && return parse(Int128, x.args[3])
        macro_name === Symbol("@uint128_str") && return parse(UInt128, x.args[3])
        macro_name === Symbol("@big_str") && return parse(BigInt, x.args[3])
    end
    return nothing
end

number_leaf(x::Unsigned) = "(uint $(8 * sizeof(x)) $(string(x)))"
number_leaf(x::Integer) = "(int $(string(x)))"
number_leaf(x::AbstractFloat) = float_leaf(x)

# What can be called or indexed: a name that isn't an operator (`1 + 2` is a call of `+`), `A{...}`, `A.b`.
name_like(x) = (x isa Symbol && !Base.isoperator(x)) || (x isa Expr && (x.head === :curly || x.head === :.))

function tree(x)
    n = number(x)
    n !== nothing && return number_leaf(n)
    x isa Bool && return "(bool $x)"
    x isa String && return "(str $(hex(codeunits(x))))"
    x isa Char && return "(char $(hex(codeunits(string(x)))))"
    x isa QuoteNode && x.value isa Symbol && return named("sym", string(x.value))
    if x isa Symbol
        (x === :nothing || x === :missing) && return "($x)"
        return named("name", string(x))
    end
    x isa Expr || no()
    args = x.args
    if x.head === :call
        if args[1] === :(=>) && length(args) == 3
            return "(pair $(tree(args[2])) $(tree(args[3])))"
        end
        # A sign is written against its number; an unsigned literal takes none.
        if args[1] === :- && length(args) == 2
            m = number(args[2])
            (m === nothing || m isa Unsigned) && no()
            return m isa AbstractFloat ? float_leaf(-m) : number_leaf(-big(m))
        end
        name_like(args[1]) || no()
        return "(" * join(["call"; tree.(args)], " ") * ")"
    elseif x.head === :curly
        (args[1] isa Symbol || (args[1] isa Expr && args[1].head === :.)) || no()
        return "(" * join(["curly"; tree.(args)], " ") * ")"
    elseif x.head === :.
        length(args) == 2 && args[2] isa QuoteNode && args[2].value isa Symbol || no()
        (args[1] isa Symbol || (args[1] isa Expr && args[1].head === :.)) || no()
        return "(dot $(tree(args[1])) $(named("name", string(args[2].value))))"
    elseif x.head === :vect
        return "(" * join(["vect"; tree.(args)], " ") * ")"
    elseif x.head === :ref
        name_like(args[1]) || no()
        return "(" * join(["ref"; tree.(args)], " ") * ")"
    elseif x.head === :tuple
        parts = map(args) do a
            if a isa Expr && a.head === :(=) && a.args[1] isa Symbol
                "(kw $(named("name", string(a.args[1]))) $(tree(a.args[2])))"
            else
                tree(a)
            end
        end
        return "(" * join(["tuple"; parts], " ") * ")"
    end
    no()
end

function line_tree(line)
    text = strip(line, ' ')
    isempty(text) && return "-"
    parsed = try
        Meta.parse(text; raise = true)
    catch
        return "-"
    end
    # A tuple is written in parentheses: `a, b` parses as one, and isn't a value line.
    parsed isa Expr && parsed.head === :tuple && !(startswith(text, "(") && endswith(text, ")")) && return "-"
    try
        tree(parsed)
    catch e
        e isa NotValue ? "-" : rethrow()
    end
end

for file in ARGS
    for (i, line) in enumerate(eachline(file))
        println(file, ":", i, "\t", line_tree(line))
    end
end
