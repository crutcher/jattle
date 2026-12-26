# Both arrays refer to the same elements. Keep the owner alive while b uses its pointer.
a = [1, 2]
GC.@preserve a begin
    b = unsafe_wrap(Array, pointer(a), 2)
    a[2] = 41
    (a[2], b[2])
end
