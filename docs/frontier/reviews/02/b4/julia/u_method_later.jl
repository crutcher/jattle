f(x::Int) = x; try; f(true); catch e; global f(x::Bool, y) = x; rethrow(e); end
