function f()
    x = 1
    error("q")
end
ci = code_lowered(f)[1]
di = ci.debuginfo
println(di.def, " | ", typeof(di.codelocs), " ", ncodeunits(di.codelocs), " | ", typeof(di.linetable))
println(Base.IRShow.buildLineInfoNode(di, :f, 1))
try; try error("orig") catch; error("in catch") end; catch; for x in current_exceptions(); println(x.exception, " / ", length(x.backtrace) > 0); end end
try; try error("orig") finally; error("in finally") end; catch e; println(e, " ", length(current_exceptions())); end
try; try error("orig") catch; rethrow(ErrorException("new")) end; catch e; println(e, " ", length(current_exceptions())); end
e = try rethrow() catch e; e end; println(e)
function br() try; return 1; finally; @goto L; end; @label L; 2 end
println(br())
