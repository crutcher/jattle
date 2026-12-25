# Prints the raw tokens that Julia's own lexer (JuliaSyntax's Tokenize) gives for a file:
# one line for each token, with its kind, its length in bytes, and its operator precedence when it
# has one (Julia 1.14's `op_precedence`, as `PREC_COMPARISON`; #366). The end marker is left out.
#
#   ../../tools/shell/julia_probe.sh tools/tokens.jl FILE      (from tests/conformance, as regenerate.sh runs it)

const Tokenize = Base.JuliaSyntax.Tokenize

function main(path)
    source = read(path, String)
    for token in Tokenize.tokenize(source)
        kind = Base.JuliaSyntax.kind(token)
        kind == Base.JuliaSyntax.K"EndMarker" && continue
        prec = token.op_precedence
        println(kind, '\t', token.endbyte - token.startbyte + 1, prec == Base.JuliaSyntax.PREC_NONE ? "" : "\t$prec")
    end
end

main(ARGS[1])
