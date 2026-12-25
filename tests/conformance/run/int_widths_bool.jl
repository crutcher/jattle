# `Bool(x)` of an integer of another width but 0 or 1 (#1645): `InexactError`.
println(Bool(0x00), " ", Bool(0x0001))
println(Bool(0x02))
