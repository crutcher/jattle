v=[1/i for i in 1:1000]; w=Float32[1/i for i in 1:1000]
println(sum(v), " ", sum(w), " ", foldl(+,v), " ", foldl(+,w), " ", sum(x->x, v), " ", sum(Base.inferencebarrier(v)))
