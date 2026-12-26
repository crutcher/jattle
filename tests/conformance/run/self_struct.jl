# A struct whose field types name it (#1008): Julia's structs are nominal and iso-recursive, the type's
# own name standing for it in its fields' types. A linked list, a tree, and the types they print.
struct Node
    value::Int
    next::Union{Nothing, Node}
end
l = Node(1, Node(2, Node(3, nothing)))
println(l)
function total(n)
    s = 0
    while n !== nothing
        s += n.value
        n = n.next
    end
    s
end
println(total(l))
println(fieldtype(Node, :next))
println(l.next isa Node, " ", l.next.next.next === nothing)
mutable struct Tree
    left::Union{Nothing, Tree}
    right::Union{Nothing, Tree}
    label::String
end
t = Tree(Tree(nothing, nothing, "a"), nothing, "root")
t.right = Tree(nothing, nothing, "b")
println(t.left.label, " ", t.right.label)
println(fieldtype(Tree, :left))
