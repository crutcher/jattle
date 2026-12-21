x = 0
# Each loop makes a new local `x` beside the global, warned at its first assignment in the
# loop's own body: not in a nested scope (#360, #367).
for i in 1:2
  for j in 1:2
    x = 2
  end
  x = 3
end
for i in 1:2
  if true
    x = 4
  end
end
y = 1
for i in 1:2
  (x, y) = (5, 6)
end
for i in 1:2
  let z = 1
    x = 7
  end
end
println(x, y)
