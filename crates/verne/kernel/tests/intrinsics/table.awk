# The fuzzer's GROUP lines as one line a row: its widths or types, cases, mismatches, cases given up and not supported.
$1 == "GROUP" {
    r = $2; if (!(r in cases)) { order[++n] = r }
    cases[r] += $4; wrong[r] += $5; gave[r] += $6; lacks[r] += $7
    split($3, t, ", ")
    for (i in t) if (!((r, t[i]) in seen)) { seen[r, t[i]] = 1; types[r] = types[r] (types[r] == "" ? "" : " ") t[i] }
    if ($8 != "" && !((r, "note") in seen)) { seen[r, "note"] = 1; note[r] = $8 }
}
END {
    print "row\tcases\tmismatches\tgave up\tnot supported\ttypes\tfirst note"
    for (i = 1; i <= n; i++) { r = order[i]; print r "\t" cases[r] "\t" wrong[r] "\t" gave[r] "\t" lacks[r] "\t" types[r] "\t" note[r] }
}
