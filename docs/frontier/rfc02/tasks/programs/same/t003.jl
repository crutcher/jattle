# Compare the split at construction without depending on a particular seed.
function t003()
    p = current_task()
    first = (p.rngState0, p.rngState1, p.rngState2, p.rngState3)
    old = p.rngState4
    t = Task(() -> nothing)
    (first == (p.rngState0, p.rngState1, p.rngState2, p.rngState3),
     p.rngState4 == old * UInt64(15074714826142052245) + UInt64(1),
     t.rngState4 == p.rngState4, istaskstarted(t))
end
