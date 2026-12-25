# unescape_string (#2120): Base's escapes, which are a literal's but for `\$` and `\'`: \x takes up to
# two hex digits, \u four, \U eight, and octal three; a backslash at the end stays. (A bad escape is
# Julia's ArgumentError, which Verne refuses.)
s = "a\\tb\\x41\\u3c0!\\U1F600\\101\\\\\\\"\\"
println(unescape_string(s))
println(repr(unescape_string("\\x4z\\u03c0f\\08")), " ", length(unescape_string("\\e\\a")))
println(unescape_string(escape_string("x\$y\"z\n")) == "x\$y\"z\n")
