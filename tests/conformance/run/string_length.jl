# A string's length counts its characters as `iterate` splits them (#744); `ncodeunits` its bytes.
println(length("héllo"), " ", ncodeunits("héllo"), " ", length(""), " ", ncodeunits(""))
println(length("\xe0\x80\x80\x80"), " ", length("\xff\xfe"), " ", length("€\xc0"), " ", length("\U1f600!"))
println(length('a'), " ", ncodeunits('a'), " ", ncodeunits('é'), " ", ncodeunits('€'), " ", ncodeunits('\U1f600'))
