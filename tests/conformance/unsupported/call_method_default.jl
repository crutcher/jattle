# A call method with a default (#1850): its methods split, the one with fewer arguments calling the
# object, `(q)(x, 2)`. Not lowered yet.
# Lifted by: #1850
println(1)
struct Q
  k::Int
end
(q::Q)(x, y = 2) = q.k + x * y
println(Q(1)(3))
