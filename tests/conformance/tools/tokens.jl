# Prints the raw tokens that Julia's own lexer (JuliaSyntax's Tokenize) gives for a file:
# one line for each token, with its kind and its length in bytes. The end marker is left out.
#
#   julia --startup-file=no tools/tokens.jl FILE

const Tokenize = Base.JuliaSyntax.Tokenize

function main(path)
    source = read(path, String)
    for token in Tokenize.tokenize(source)
        kind = Base.JuliaSyntax.kind(token)
        kind == Base.JuliaSyntax.K"EndMarker" && continue
        println(kind, '\t', token.endbyte - token.startbyte + 1, token.suffix ? "\tsuffix" : "")
    end
end

main(ARGS[1])
