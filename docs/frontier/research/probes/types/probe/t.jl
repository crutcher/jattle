struct Pair2{A,B} end
struct Ref2{T} end
Kappa(T) = Pair2{Y, <:Neg(Y)} where Y>:T
Neg(T) = Pair2{Z, <:T} where Z>:Union{}
