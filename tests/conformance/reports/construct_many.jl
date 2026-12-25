# `Float64` of several arguments, none of whose types meets a constructor of it (#1649): the same
# candidates as for one.
f(x) = x
Float64(f, (1, 2.5), 1:3, :a)
