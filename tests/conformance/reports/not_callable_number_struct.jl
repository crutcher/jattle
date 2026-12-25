# An instance of a struct under `Number`, called (#1801): rc1 hints at a missing operator.
struct Meters <: Number
  v::Int
end
m = Meters(3)
m(2)
