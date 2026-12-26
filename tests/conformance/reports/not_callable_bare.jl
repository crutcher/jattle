# A symbol, called in a program with no definitions (#1801): there are no methods to look up, and rc1
# says its objects are not callable. The argument is evaluated first.
s = :x
println("before")
s(println("argument"))
