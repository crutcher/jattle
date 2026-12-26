# One child is blocked. A second has just been queued. There is no join.
function t006()
    c = Channel{Int}(0)
    a = @async take!(c)
    yield()
    b = @async 42
    (istaskstarted(a), istaskdone(a), istaskstarted(b))
end
