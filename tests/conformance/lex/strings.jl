"plain" "" "with \"escape\" and \n" "a $b c" "a $(b + "c") d" "\$ not"
'c' '\n' '\'' 'ab' '' a' a'' (b)' [c]' 1'
"""triple "quoted" text""" """
  indented
  """
`cmd` `a $b` ```triple `x` cmd```
r"raw \d $x" b"bytes" raw"a\"b" v"1.2"suffix x"a"flag
:sym :(a + b) :+ ::T
"unclosed
