# A division by an unsigned zero (#1645): `DivideError`, mixed or not.
println(div(7, 0x02), " ", 0xff ÷ 0x10)
println(-1 ÷ 0x00)
