# A channel serializes the two writes. No shared unsynchronized counter.
function t008()
    c = Channel{Int}(2)
    @sync begin
        Threads.@spawn put!(c, 1)
        Threads.@spawn put!(c, 2)
    end
    (take!(c), take!(c))
end
