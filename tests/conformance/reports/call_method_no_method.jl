# A call method with no method for the arguments (#1850): rc1 names the callee `(::Q)`, and lists
# the candidate by its signature after it.
struct Q
  k::Int
end
(q::Q)(x::Int) = q.k + x
Q(2)("a")
