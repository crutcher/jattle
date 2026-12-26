# `nothing`, called inside a function (#1801): its objects are not callable, with no hint.
apply_to(f, x) = f(x)
apply_to(nothing, 'c')
