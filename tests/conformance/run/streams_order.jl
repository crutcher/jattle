# Writes to stdout and warnings to stderr, in the order they happen (#957). `streams_order.merged` has
# Julia's output with both streams in one pipe.
println(1)
x = 1
for i in 1:2
    x = i
end
println(2)
y = 1
while y < 1
    y = 2
end
print(3)
println(x + y)
