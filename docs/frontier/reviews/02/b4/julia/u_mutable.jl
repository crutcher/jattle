mutable struct M <: Exception; n; end; try; throw(M(1)); catch e; e.n = 2; rethrow(); end
