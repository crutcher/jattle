# `rethrow()` in a callee throws what its caller is handling.
k() = rethrow()
try; div(1, 0); catch; k(); end
