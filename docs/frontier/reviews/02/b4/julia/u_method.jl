f(x::Int) = x; try; f(true); catch e; rethrow(e); end
