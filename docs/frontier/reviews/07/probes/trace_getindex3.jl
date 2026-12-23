# Which _unsafe_getindex! method does non-scalar indexing reach, by number of indices?
for (A, I) in ((collect(1.0:4.0), (1:2,)),
               (reshape(collect(1.0:12.0), 3, 4), (1:2, Colon())),
               (reshape(collect(1.0:24.0), 2, 3, 4), (1:2, Colon(), 1)))
    Is = Base.to_indices(A, I)
    m = which(Base._unsafe_getindex!, Tuple{typeof(A), typeof(A), map(typeof, Is)...})
    println(length(I), " indices: line ", m.line, ", generator: ", isdefined(m, :generator))
end
A = reshape(collect(1.0:24.0), 2, 3, 4)
println(A[1:2, :, 1])
