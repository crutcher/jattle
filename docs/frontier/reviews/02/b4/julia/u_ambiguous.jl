f(x::Int, y) = 1; f(x, y::Int) = 2; try; f(1, 2); catch e; rethrow(e); end
