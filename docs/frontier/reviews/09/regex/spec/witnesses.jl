# The answers rc1 gives for the witnesses in specs/Lib.antt's checks (proofs/Lib.antt).
#   $JULIA witnesses.jl > witnesses.out
show_m(r, s) = (m = match(r, s); println(rpad(repr(r), 44), rpad(repr(s), 14),
    m === nothing ? "nothing" : (m.offset, m.match, m.captures)))
err(p, f = "") = try; Regex(p, f); println(rpad(repr(p) * " " * f, 58), "compiles"); catch e; println(rpad(repr(p) * " " * f, 58), sprint(showerror, e)); end
println("# Rule 1: a capture in a repeated group keeps its last value.")
show_m(r"(?:(a)|b)+", "ab")
println("# Rule 2: a bounded repeat is copies; an unbounded loop stops after an empty iteration.")
show_m(r"((?!x)|a){0,2}1", "a1")
show_m(r"((?!x)|a)*1", "a1")
show_m(r"(a?)*", "aa")
show_m(r"(a?){0,3}", "aa")
println("# Rule 3: under x, white space may sit between a quantifier and its ? or +.")
show_m(r"a+ ?"x, "aaa")
show_m(r"a+ ?", "aaa")
show_m(r"a{2} ?"x, "aaa")
println("# Rule 4: quantified anchors are errors.")
for p in ("^*", "a\$+", "\\b{2}", "\\A?", "\\z*", "\\Z+", "\\B{1,3}")
    err(p)
end
println("# Rule 5: a counted quantifier with nothing before it is an error.")
for (p, f) in (("{2}", ""), (" {2}", "x"), ("a|{2}", ""), ("({2})", ""), ("x{2}", ""))
    err(p, f)
end
println("# Base's patterns.")
const align_real = r"^(.*?)((?:(?:[\.eE]|(?<=\d)[fF]).*)?)$"
const align_complex = r"^(.*[^ef][\+\-])(.*)$"
const align_rational = r"^(.*?/)(/.*)$"
for s in ("1.5", "12", "1.0e10", "1f0", "-3.25e-7", "Inf", "NaN", "1.0f0")
    show_m(align_real, s)
end
for s in ("1.0 + 2.0im", "1.0e-5 - 2.0im", "3 + 4im")
    show_m(align_complex, s)
end
for s in ("1//2", "-3//4")
    show_m(align_rational, s)
end
show_m(r"In\[[0-9]+\]"a, "x In[12] y")
show_m(r"[A-Za-z0-9]+", "  ab_9")
