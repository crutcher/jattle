# The character classes of a `Char` (#1757): `isspace`, `isprint`, `isletter`, `isnumeric`, `ispunct`,
# `isdigit`, `isxdigit`, `iscntrl` and `isascii`, on ASCII, non-ASCII letters and digits, U+3000, U+2028
# (a space from 1.14), a combining mark, a wide character, a malformed `Char` and overlong ones.
function classes(c)
    println(repr(c), " ", isspace(c), " ", isprint(c), " ", isletter(c), " ", isnumeric(c), " ", ispunct(c), " ",
        isdigit(c), " ", isxdigit(c), " ", iscntrl(c), " ", isascii(c))
end
classes('a')
classes('F')
classes('g')
classes('7')
classes(' ')
classes('\t')
classes('\x7f')
classes('!')
classes('\u85')
classes('\u9f')
classes('\ua0')
classes('é')
classes('٣')
classes('¿')
classes('\u3000')
classes('\u2028')
classes('\u0301')
classes('中')
classes("\xff"[1])
classes("\xc0\x80"[1])
classes("\xc0\xa0"[1])
classes("\xe0\x80\xa0"[1])
f = isletter
println(f, " ", f('x'), " ", f('1'))
