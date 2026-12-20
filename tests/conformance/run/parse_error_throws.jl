# A statement that throws before a syntax error: its exception is what Julia reports.
println(1)
println(1 ÷ 0)
x = (1 +
