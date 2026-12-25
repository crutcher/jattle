r(n) = n == 0 ? 0 : 1 + r(n-1)
for n in (10_000, 100_000, 1_000_000, 10_000_000)
    try; println(n, " ", r(n)); catch e; println(n, " ", typeof(e)); end
end
r2(n) = r2(n+1)
r2(0)
