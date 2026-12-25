# Interpreted at top level: Julia's handler sees it.
f(n) = f(n + 1) + 1
try; f(1); catch e; println(typeof(e)); end
