# Prints the parse tree that Julia's own parser (JuliaSyntax) gives for a file, as an
# S-expression with one node on each line. A child is indented two spaces more than its
# parent. An inner node is `(head`, a leaf is its text as JuliaSyntax shows it, and each
# `)` follows the last child of the node it closes. Joining the lines with single spaces
# gives exactly the tree that JuliaSyntax shows on one line.
#
# Source that does not parse still gives a tree, with error nodes in it: an inner node
# whose head starts with `error`, or a leaf in parentheses such as `(error)` or `(Error**)`.
# After the tree comes one line for each diagnostic, ordered by first byte:
#
#   LEVEL <tab> FIRST <tab> LAST <tab> MESSAGE
#
# LEVEL is `error` or `warning`. FIRST and LAST are the first and last byte of the range,
# counted from 1. LAST is FIRST - 1 when the range is empty, a point just before FIRST.
#
#   ../../tools/shell/julia_probe.sh tools/tree.jl FILE      (from tests/conformance, as regenerate.sh runs it)

const JuliaSyntax = Base.JuliaSyntax

function print_node(node, indent)
    print("  "^indent)
    if JuliaSyntax.is_leaf(node)
        text = sprint(show, node)
        occursin('\n', text) && error("a leaf holds a line break: ", repr(text))
        print(text)
        return
    end
    print('(', JuliaSyntax.untokenize(JuliaSyntax.head(node)))
    for child in JuliaSyntax.children(node)
        println()
        print_node(child, indent + 1)
    end
    print(')')
end

function main(path)
    source = read(path, String)
    stream = JuliaSyntax.ParseStream(source)
    JuliaSyntax.parse!(stream; rule=:all)
    print_node(JuliaSyntax.build_tree(JuliaSyntax.SyntaxNode, stream), 0)
    println()
    for diagnostic in stream.diagnostics
        println(diagnostic.level, '\t', diagnostic.first_byte, '\t', diagnostic.last_byte, '\t', diagnostic.message)
    end
end

main(ARGS[1])
