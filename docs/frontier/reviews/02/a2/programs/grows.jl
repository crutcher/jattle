# 100,000 live objects in a list, while a million others are made and dropped.
mutable struct Node
    value
    next
end
function build(l, n)
    i = 0
    while i < n
        l = Node(i, l)
        i = i + 1
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
        Node(i, l)
    end
    l
end
function main(n)
    l = nothing
    k = 0
    while k < n
        l = build(l, 10000)
        k = k + 1
    end
    l.value
end
println(main(10))
