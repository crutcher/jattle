f(x::Int) = x; try; f(true); catch e; global f(x::Bool) = x; rethrow(e); end
