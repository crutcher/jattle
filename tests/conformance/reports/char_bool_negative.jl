# The NUL character minus `true` (#1643): an Int32 sum, so `convert`, where an Int64's is `trunc`.
println('\x01' - true)
println('\0' - true)
