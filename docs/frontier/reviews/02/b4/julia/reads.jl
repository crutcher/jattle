# Types, fields, and two reads of `e`.
f(x::Int) = x
mutable struct M <: Exception; n; end
struct S <: Exception; n; end
try; div(1, 0); catch e; println(typeof(e), " ", e isa DivideError, " ", e isa ErrorException, " ", e isa Exception, " ", e === e); end
try; error("no"); catch e; println(e.msg, " ", typeof(e.msg)); end
try; undefined_name; catch e; println(e.var, " ", e.scope, " ", typeof(e.world), " ", typeof(e.scope)); end
g() = (println(zz); zz = 1)
try; g(); catch e; println(e.var, " ", repr(e.scope)); end
try; f(true); catch e; println(e.f, " ", e.args, " ", e.f === f, " ", typeof(e.world)); end
try; div(1, 0); catch; a = current_exceptions()[end].exception; b = current_exceptions()[end].exception; println(a === b); end
try; error("no"); catch; a = current_exceptions()[end].exception; b = current_exceptions()[end].exception; println(a === b, " ", a === ErrorException("no")); end
try; throw(M(1)); catch; a = current_exceptions()[end].exception; b = current_exceptions()[end].exception; println(a === b, " ", a === M(1)); end
try; throw(S(1)); catch e; println(e === S(1)); end
try; throw(42); catch e; println(e, " ", typeof(e)); end
try; throw(StackOverflowError()); catch e; println("caught ", typeof(e)); end
