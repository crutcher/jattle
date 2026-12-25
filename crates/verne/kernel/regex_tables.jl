# julia regex_tables.jl src/regex_tables.rt   (rc1): what `src/regex.rt` needs to know of Unicode as PCRE2 has it.
const ALL = [Char(c) for c in 0:0x10ffff if !(0xd800<=c<=0xdfff)]
const A = String(copy(ALL))
set(p) = (s=BitSet(); for m in eachmatch(Regex(p), A); push!(s, Int(m.match[1])); end; s)
function ranges(s)
  r=Tuple{Int,Int}[]
  for c in sort!(collect(s))
    (!isempty(r) && r[end][2]+1==c) ? (r[end]=(r[end][1],c)) : push!(r,(c,c))
  end
  r
end
function list(io, name, doc, rows)
  println(io, "\n/// ", doc)
  println(io, "pub const ", name, ": [(u32, u32); ", length(rows), "] = [")
  for part in Iterators.partition(rows, 8)
    println(io, "    ", join(["(0x$(string(a,base=16)), 0x$(string(b,base=16)))" for (a,b) in part], ", "), ",")
  end
  println(io, "];")
end
open(ARGS[1], "w") do io
  println(io, "//! Unicode as rc1's PCRE2 has it, where the image's table (utf8proc's) won't do. `regex_tables.jl` makes this file by asking rc1.")
  cn = set("\\p{Cn}")
  list(io, "UNASSIGNED", "Code points that utf8proc has and PCRE2's version of Unicode doesn't: ranges.",
       ranges(BitSet(c for c in cn if isvalid(Char, c) && Base.Unicode.category_code(Char(c)) != 0)))
  # classes of characters that are the same when case is ignored: each member names the next, round and round
  esc(c) = isletter(c)||isdigit(c)||Int(c)>127 ? string(c) : "\\"*string(c)
  cased = [c for c in ALL if lowercase(c)!=c || uppercase(c)!=c || titlecase(c)!=c]
  C = String(cased)
  next = Tuple{Int,Int}[]
  for c in cased
    got = sort!(Int[Int(x.match[1]) for x in eachmatch(Regex(esc(c),"i"), C)])
    length(got) < 2 && continue
    i = findfirst(==(Int(c)), got)
    push!(next, (Int(c), got[mod1(i+1, length(got))]))
  end
  list(io, "FOLD", "Code points that are others when case is ignored: each with the next of its class, in a circle.", next)
  for (name, script) in [("HAN","Han"), ("LATIN","Latin"), ("GREEK","Greek"), ("CYRILLIC","Cyrillic"), ("HIRAGANA","Hiragana"),
                         ("KATAKANA","Katakana"), ("ARABIC","Arabic"), ("HEBREW","Hebrew")]
    list(io, name, "`\\p{$script}`, which means the script's extensions: ranges.", ranges(set("\\p{$script}")))
  end
  texts = Tuple{Int,String}[]
  for i in vcat(-200:-1, 1:400)
    text = try Base.PCRE.err_message(i) catch; continue end
    push!(texts, (i, text))
  end
  println(io, "\n/// PCRE2's text for each of its errors.")
  println(io, "pub const ERRORS: [(i32, &str); ", length(texts), "] = [")
  foreach(t -> println(io, "    (", t[1], ", ", replace(repr(t[2]), "\\\$" => "\$"), "),"), texts)
  println(io, "];")
end
