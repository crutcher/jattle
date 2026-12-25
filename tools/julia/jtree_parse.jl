# For tools/typescript/src/jtree_check.ts (#748): each line of standard input is a source in hex. For each,
# one line out: JuliaSyntax's tree of it, as an S-expression on one line with each leaf's kind
# (`(toplevel (call-i a::Identifier +::Identifier 1::Integer))`), or `error` and the first
# diagnostic's message if it doesn't parse cleanly.
const JS = Base.JuliaSyntax

for line in eachline(stdin)
    src = String(hex2bytes(strip(line)))
    stream = JS.ParseStream(src)
    JS.parse!(stream; rule = :all)
    errs = [d for d in stream.diagnostics if d.level == :error]
    if !isempty(errs)
        println("error ", replace(errs[1].message, '\n' => ' '))
    else
        tree = JS.build_tree(JS.SyntaxNode, stream)
        println(replace(sprint(io -> show(io, MIME"text/x.sexpression"(), tree; show_kind = true)), '\n' => "\\n"))
    end
    flush(stdout)
end
