# A number, called (#1801): rc1 says its objects are not callable, then hints at a missing operator
# (`noncallable_number_hint_handler`). The arguments are evaluated first.
twice(x) = 2x
x = twice(1)
x(println("args"), 2.5)
