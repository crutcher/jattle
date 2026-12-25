# LinearAlgebra, which the default image loads, consults inference through promote_op (RFC 06, Evidence).
# matrix * vector is matop_dest at matmul.jl:136, matrix * matrix at :135, adjoint at adjtrans.jl:64.
println(Any[1 2; 3 4] * Any[1, 2])
println(Any[1 2; 3 4] * Any[1 2; 3 4])
println(Real[1, 2]')
