# Two rules the difftest turned up, pinned down on Julia 1.14.0-rc1 (PCRE2 10.50).
show_m(r, s) = (m = match(r, s); println(rpad(repr(r), 28), rpad(repr(s), 8), m === nothing ? "nothing" : (m.match, m.captures)))
# 1. An empty iteration of a repeated group: does it set the group's captures?
show_m(r"(a?)*", "aa")
show_m(r"(a?){0,3}", "aa")
show_m(r"(a|){0,3}", "aa")
show_m(r"((?!x)|a){0,2}1", "a1")
show_m(r"((?!x)|a)*1", "a1")
show_m(r"(|a){0,2}1", "a1")
show_m(r"(?:(b)|a|()){0,3}c", "bac")
show_m(r"(?:(b)|a|(?=c)()){0,3}c", "bac")
# 2. Free spacing: white space between a quantifier and a following ? or +.
show_m(r"a+ ?"x, "aaa")
show_m(r"a{2} ?"x, "aaa")
show_m(r"a+ +"x, "aaa")
show_m(r"a {2}"x, "aaa")
for p in ("a+ {2}", " {2}", "( {2})")
    try; Regex(p, "x"); println(repr(p), " compiles"); catch e; println(repr(p), " ", sprint(showerror, e)); end
end
