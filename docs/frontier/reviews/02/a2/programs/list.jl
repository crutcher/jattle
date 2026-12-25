# A list of 100,000 live objects, growing, then walked, in calls of 10,000.
mutable struct Node
    value
    next
end
function build(l, i, n)
    while i < n
        l = Node(i, l)
        i = i + 1
    end
    l
end
function total(l, s, n)
    while n > 0
        s = s + l.value
        l = l.next
        n = n - 1
    end
    (l, s)
end
function main(n)
    l = nothing
    k = 0
    while k < n
        l = build(l, k * 10000, (k + 1) * 10000)
        k = k + 1
    end
    r = (l, 0)
    while k > 0
        r = total(r[1], r[2], 10000)
        k = k - 1
    end
    r[2]
end
println(main(10))
