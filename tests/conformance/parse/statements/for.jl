for i in x end
for i = x end
for i in x a end
for i in x; a end
for i in x; a; end
for i in x
end
for i in x
    a
end
for i in x
    a
    b
end
for i = 1:n
    a
end
for i in 1:n
    a
end
for i in 1:2:n
    a
end
for i in x, j in y
    a
end
for i = x, j = y
    a
end
for i in x, j = y
    a
end
for i in x, j in y, k in z
    a
end
for i in 1:n, j in 1:i
    a
end
for (a, b) in x
    c
end
for (a, b) = x
    c
end
for (i, (a, b)) in x
    c
end
for outer i in x
    a
end
for outer i = x
    a
end
for outer i in x, outer j in y
    a
end
for outer in x
    a
end
for i::Int in x
    a
end
for _ in x
    a
end
for i in x
    for j in y
        a
    end
end
for i in x
    if a
        continue
    end
    break
end
for i in f(x) g(y) end
for i in (a, b)
    c
end
for i in [1, 2]
    c
end
for x in xs, y in ys a end
for i = 1:2; a; b; end
for i in a:b c end
for i in x # comment
    a
end
for i in
    x
    a
end
x = for i in y a end
for i in x
    a
end + 1
for x.y in z
    a
end
for x[1] in z
    a
end
