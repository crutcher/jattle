# Bidirectional formatting (#43): a string's or command's chunk, or a block comment, whose embeddings
# (LRE RLE LRO RLO, closed by PDF) and isolates (LRI RLI FSI, closed by PDI) don't balance on its last
# line is ErrorBidiFormatting. A line comment and a character never are.
# Unbalanced, and balanced; the order isn't checked, and the two kinds are counted apart.
"a‪b" "a‫‬b" "‭‮‬‬" "‬‪" "‬"
"⁦" "⁧⁩" "⁨⁦⁩⁩" "‪⁩" "⁦‬"
# The code points beside the nine aren't counted.
"  ⁥⁪"
# A line feed starts over, even in the middle of a chunk; a CR doesn't.
"a‪
b" "a‪
b" "a‪b"
# A triple-quoted literal's line break ends a chunk and starts over; a lone CR ends it, but not the count.
"""a‪
b‬
""" """a‪b"""
# A continuation (a \ and a line feed, or CR LF) starts over where it ends the chunk; a \ and a lone CR doesn't.
"a‪\
b" "a‪\
b" "a‪\b"
# After a triple-quoted chunk that ends with a lone CR, a continuation doesn't help: the chunk ended first.
"""a‪\
b"""
# An escaped control counts; so does one in a raw string, where a \ and a line feed is just text.
"a\‪" "a\‪\‬" raw"a‪" raw"a‪\
b" raw"""x⁧"""
# Commands, characters, and the chunks around interpolation, each on its own.
`ls ⁦` ```‪‬``` '‪' '⁩' "$(x)⁦" "‪$(x)‬" "‪$x" "$x‪‬"
# Block comments, nested or not, and line comments.
#= a‪ =# x #= ‪‬ =# y #= ‪
 =# z #= #= ⁦ =# =# w #= ‪ #= ‬ =# =#
# a line comment ‪ is a comment
x # ‮ after code
# Unclosed: a block comment at the end is ErrorEofMultiComment, whatever it holds.
#= ‪