# An error inside Base, reached through a higher-order Base function: Base frames between the user's.
check(x) = x > 2 ? throw(ArgumentError("too big: $x")) : x
total(xs) = sum(map(check, xs))
total((1, 2, 3))
