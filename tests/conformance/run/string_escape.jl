# escape_string (#2120): each character as `repr` writes it inside the quotes, but `$` as itself
# (its `esc` is only `"`): a NUL before a digit is `\x00`, a bad byte `\x` and its digits, and a
# non-printing character `\u` with two digits, or four before a hex digit.
println(escape_string("a\$b\"c\\d"))
println(escape_string("tab\tnl\n\0" * "7"))
println(escape_string("é\u85g\u0085" * "a"))
println(escape_string("ok\xff\xc3"), " ", length(escape_string("\e")))
