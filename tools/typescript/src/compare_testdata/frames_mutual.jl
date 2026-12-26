# Mutual recursion that overflows: the repeated block is two frames long.
ping(n) = pong(n + 1) + 1
pong(n) = ping(n + 1) + 1
ping(0)
