# A float that isn't an integer, converted to `Integer` (#836): the `InexactError` names `Int64`, the type
# Julia's constructor picks.
println(convert(Signed, 2.0))
convert(Integer, 2.5)
