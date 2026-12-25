# The fields of the types that could come first.
try; (1, 2)[9]; catch e; println(repr(e.a), " ", repr(e.i)); end
try; 5[9]; catch e; println(repr(e.a), " ", repr(e.i)); end
try; (1:3)[9]; catch e; println(repr(e.a), " ", repr(e.i)); end
try; 5[1, 2]; catch e; println(repr(e.a), " ", repr(e.i)); end
try; Int(1.5); catch e; println(repr(e.func), " ", repr(e.args)); end
try; if 1; end; catch e; println(repr(e.func), " ", repr(e.context), " ", repr(e.expected), " ", repr(e.got)); end
