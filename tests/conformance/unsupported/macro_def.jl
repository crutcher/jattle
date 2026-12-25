# A macro, defined and called (epic #31, M12).
# Lifted by: #31
println(1)
macro twice(e)
    :($e; $e)
end
@twice println(2)
