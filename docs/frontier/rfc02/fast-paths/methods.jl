# Reach Base through ordinary calls. Only the resulting methods are used in the proofs.
t001() = mod(-7, 3)
t002() = mod(7, 0)
t003() = rem(7, -3)
t004() = div(7, -3)
t005() = fld(-7, 3)
t006() = cld(7, 3)
t007() = 5 <= 5
t008() = 5 != 6
t009() = 7 << -1
t010() = -7 >> 65
t011() = -7 >>> 4
t012() = div(typemin(Int64), -1)
t013() = rem(typemin(Int64), -1)
t014() = fld(0, 5)
t015() = cld(0, -7)
t016() = 7 << 9
t017() = -7 >> -1
t018() = -7 >>> -2
square(x) = x^2
t019() = square(-3)
t020() = fld(1, 0)
t021() = cld(typemin(Int64), -1)
zeroth(x) = x^0
firstpow(x) = x^1
cube(x) = x^3
t022() = zeroth(-23)
t023() = firstpow(4)
t024() = cube(9)
reciprocal(x) = x^-1
inverse_square(x) = x^-2
t025() = reciprocal(3)
t026() = inverse_square(-17)
t027() = reciprocal(0)
