# Candidates that match as many arguments print in definition order under verne, and in the order of
# Julia's method table under Julia (#690): here Julia prints the fourth method before the second.
r(x::AbstractFloat) = 1
r(x::Signed, y::Signed) = 2
r(x::Number, y::Number, z::Number) = 3
r(x::Real, y::Integer, z::Bool, w) = 4
println(r(1.0))
r(1, 2, 3, 4, 5)
