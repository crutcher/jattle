# stdout and stderr interleaving.
println("a"); println(stderr, "E"); println("b")
print("c"); print(stderr, "F"); println("d")
@warn "w"; println("e")
