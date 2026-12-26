const lt = Core.Intrinsics.slt_int
const minus = Core.Intrinsics.sub_int
down(n) = lt(0, n) ? down(minus(n, 1)) : n
t001() = down(3)
