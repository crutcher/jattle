# Inside a character with one after it: `StringIndexError` offers both valid indices (#1581).
s = "a€b"
println(s[2], s[5])
s[4]
