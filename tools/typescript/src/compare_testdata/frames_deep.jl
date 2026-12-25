# An error two calls deep, thrown by Base's `error`: Base's frame, then the user's.
inner(x) = error("too deep: ", x)
function outer(x)
    y = inner(x + 1)
    y + 1
end
outer(1)
