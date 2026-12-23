function runs(f); n=0; prev=nothing; for u in 0:0x10ffff; v=f(u); v==prev || (n+=1; prev=v); end; n; end
cat(u)=ccall(:utf8proc_category,Cint,(UInt32,),u)
println("category runs ",runs(cat))
println("width runs ",runs(u->ccall(:utf8proc_charwidth,Cint,(UInt32,),u)))
for f in (:utf8proc_toupper,:utf8proc_tolower,:utf8proc_totitle)
  n = @eval count(u->ccall($(QuoteNode(f)),UInt32,(UInt32,),u)!=u, UInt32(0):UInt32(0x10ffff)); println(f," changed ",n) end
# grapheme/casefold
println("NFKD changed ", count(u->(!(0xd800<=u<=0xdfff) && Base.Unicode.isassigned(u) && Base.Unicode.normalize(string(Char(u)),:NFKD)!=string(Char(u))), 0:0x10ffff))
println("casefold changed ", count(u->(!(0xd800<=u<=0xdfff) && Base.Unicode.isassigned(u) && Base.Unicode.normalize(string(Char(u)),casefold=true)!=string(Char(u))), 0:0x10ffff))
