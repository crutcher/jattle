println(match(r"(?<y>\d+)-(\d+)", "2026-12")); println(replace("abc", r"(.)" => s"\1\1")); r = Regex("(a+)+$"); println(occursin(r, "a"^40*"b")); println(Regex("("))
