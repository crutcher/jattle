# Identifiers through grapheme clusters (#42): an identifier goes on through any character that
# doesn't start a new cluster, and through a ZWJ or ZWNJ inside one, but not one that ends it.
x́y = 1
x🏽 + a👍🏽
x‍
x‍‍
a‌ b
x‍😀
👨‍👩‍👧 = 2
x🇦🇨🇦
x्क k्ष
ൎ!= 1
a!=b
x؀!=y
각 = 각
é̂̃ é
x
y
x⃣ y️
