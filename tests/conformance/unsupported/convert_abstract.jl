# `convert(Integer, 2.0)` (#740): a conversion to an abstract type the value isn't in (Julia gives `2`)
# isn't modelled yet; nor is Julia's `MethodError` for one that has none, whose candidates name Base's
# methods.
println(convert(Integer, 2.0))
