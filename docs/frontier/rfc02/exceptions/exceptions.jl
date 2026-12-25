# What `e` is in `catch e`, and what it prints uncaught, for each exception that Verne throws and handlers could not
# catch before `rfc02/next`: its type, each field as `println` writes it, and the first line of its text. The driver's
# cases (`docs/frontier/reviews/02/b1/driver/src/kinds.rt`) are these programs by hand.
struct S; n; end
p = -1
show_e(e) = (println(typeof(e)); foreach(n -> println(getfield(e, n)), filter(!=(:world), fieldnames(typeof(e)))); println("# ", first(eachsplit(sprint(showerror, e), '\n'))))
macro t(x) :(try; $(esc(x)); catch e; Base.invokelatest(show_e, e); end) end
@t "aé"[3]
@t Int64(2.5)
@t Char(-1)
@t Char(2097152)
@t Int64('\xff')
@t 2^p
@t (1, 2)[3]
@t (1:3)[2, 5]
try; include_string(Main, "x = 1; if x; end"); catch e; show_e(e.error); end
@t fieldtype(1, 1)
@t S(1).b
@t (1).x
@t (1, 2).x
@t Int64("a")
@t (1,) < (nothing,)
