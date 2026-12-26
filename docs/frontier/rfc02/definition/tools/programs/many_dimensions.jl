# The dimensions of unsafe_wrap, one of them computed from a pointer. Run with tools/compare.py.
# Both arrays wrap one element. The computed dimension can still
# carry a pointer's place when it reaches the tuple reader.
function t001()
    a = [42]
    GC.@preserve a begin
        p = pointer(a)
        size(unsafe_wrap(Array, p, (1, 1)))
    end
end

function t002()
    a = [42]
    GC.@preserve a begin
        p = pointer(a)
        x = Int(p)
        n = x - ((x ⊻ 85) ⊻ 85) + 1
        size(unsafe_wrap(Array, p, (n, 1)))
    end
end
