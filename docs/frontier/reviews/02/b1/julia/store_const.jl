# A refused store of a call's value, by a constant: the store throws after `q` returned.
z() = 1
q() = "s"
try; global z = q(); catch; println(1); end
