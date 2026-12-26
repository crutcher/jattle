# A tuple, called (#1801): rc1 says its objects are not callable, with no hint.
pair(a, b) = (a, b)
t = pair(1, 2.5)
t(3)
