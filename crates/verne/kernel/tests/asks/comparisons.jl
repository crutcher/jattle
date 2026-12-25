# asks: integer null 5 1
# asks: integer same 12 1
# asks: integer other 6 2
# Each comparison of two pointers makes two integers: five with null (which is no object's), four and two differences inside of one array,
# and three between two arrays.
function f()
    a = Memory{Int}(undef, 8); b = Memory{Int}(undef, 8)
    p = pointer(a); q = pointer(b); n = 0
    for _ in 1:5; n += p == C_NULL; end
    for _ in 1:4; n += p == p + 8; end
    for _ in 1:3; n += p == q; end
    for _ in 1:2; n += Int((p + 16) - p); end
    n
end
f()
