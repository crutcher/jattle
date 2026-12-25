# A mutable exception changed in the catch block, then thrown on, in the three ways; and how many are being handled.
mutable struct M <: Exception; n; end
depth() = length(current_exceptions())
for again in (e -> rethrow(), e -> rethrow(e), e -> throw(e))
    try
        try; throw(M(1)); catch e; e.n = 2; again(e); end
    catch e2
        println(e2.n, " ", depth())
    end
end
try; try; div(1, 0); catch e; rethrow(M(7)); end; catch e2; println(typeof(e2), " ", depth()); end
keep() = try; error("no"); catch e; e; end
k = keep(); println(depth()); try; throw(k); catch e; println(e === k); end
