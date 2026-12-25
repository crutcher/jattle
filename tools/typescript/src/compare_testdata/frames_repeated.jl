# Unbounded recursion: Julia folds the repeated frames into a count.
down(n) = down(n + 1) + 1
function start()
    down(0)
end
start()
