# `fieldtype(Tuple{Int, Bool}, 1)` (#740): a field type of a type that isn't a struct isn't modelled yet,
# nor is Julia's `BoundsError` for a field a struct hasn't.
println(fieldtype(Tuple{Int, Bool}, 1))
