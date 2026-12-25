# Lowers one outside program with rc1, statement by statement, as rc1 itself does: each statement is lowered when those before it have run.
#
#     julia lower.jl PROGRAM.jl OUT.jls            a script: its statements
#     julia lower.jl --docs INPUTS.txt OUT.jls     an example of the documentation: inputs, with a line of `\x01` after each
#
# OUT.jls has a list of inputs, each `(silent, steps)`. A step is `(:thunk, CodeInfo)`, `(:value, x)` for a literal, or `(:cant, why)`.
# A script is one input. After a statement that throws, a script is over, and an example goes on with its next input.
using Serialization

function statements!(steps, @nospecialize(x))
    x isa LineNumberNode && return
    x isa Expr && x.head === :toplevel && return foreach(y -> statements!(steps, y), x.args)
    x isa Expr && x.head in (:error, :incomplete) && (push!(steps, (:cant, "it has a syntax error")); throw(x))
    y = try
        Meta.lower(Main, x)
    catch
        push!(steps, (:cant, "a macro throws")); rethrow()
    end
    y isa Expr && y.head === :toplevel && return foreach(z -> statements!(steps, z), y.args)
    if y isa Symbol || y isa GlobalRef
        g = y isa Symbol ? GlobalRef(Main, y) : y
        y = Meta.lower(Main, :(Core.getglobal($(g.mod), $(QuoteNode(g.name)))))
    end
    if y isa Expr && y.head === :thunk
        push!(steps, (:thunk, copy(y.args[1])))
    elseif y isa Expr && y.head === :module
        push!(steps, (:cant, "it has a `module`"))
    elseif y isa Expr && y.head === :error
        push!(steps, (:cant, "it has a syntax error"))
    elseif y isa Expr
        push!(steps, (:cant, string("a statement lowers to `", y.head, "`")))
    else
        push!(steps, (:value, y isa QuoteNode ? y.value : y))
    end
    Core.eval(Main, x)
end

docs = ARGS[1] == "--docs"
text = read(ARGS[end-1], String)
sources = docs ? split(text, "\n\x01\n"; keepempty = false) : [text]
inputs = map(sources) do s
    steps = Any[]
    try
        for x in Meta.parseall(s; filename = docs ? "REPL" : "program.jl").args
            invokelatest(statements!, steps, x)
        end
    catch e
        # rc1 throws here too, when it runs the last step
        e isa InterruptException && rethrow()
    end
    (endswith(rstrip(s), ';'), steps)
end
foreach(((_, steps),) -> foreach(((kind, x),) -> kind === :cant && println(stderr, "\nCANT ", x), steps), inputs)
serialize(ARGS[end], inputs)
# a type of the program's own, written into its code, can't be read back by a process that doesn't have it yet
