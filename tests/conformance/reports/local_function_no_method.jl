# A local function of two methods called with an argument neither takes (#1661, #1732): rc1 names it
# `sq`, not anonymous, its one type `#sq#sq##0`, and lists both methods, the one matching more first.
let
  sq(x::Int) = x * x
  sq(x, y) = x * y
  println(sq(3), sq(3, 4))
  sq(1.5)
end
