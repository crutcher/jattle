# A small callee that Julia inlines into its caller: the frame is marked `[inlined]`.
@inline half(x) = div(x, 0)
function whole(x)
    half(x) + half(x + 1)
end
whole(3)
