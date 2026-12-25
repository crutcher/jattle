# asks: integer - 11 10
# asks: pointer - 1 1
# The addresses of ten arrays, the last one twice: the second time it is made a pointer again.
function f()
    for i in 1:10
        p = pointer(Memory{Int}(undef, 3))
        UInt(p)
        i == 10 && Ptr{Int}(UInt(p))
    end
    UInt(C_NULL)
end
f()
