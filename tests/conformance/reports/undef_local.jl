# An unassigned local's UndefVarError names local scope (#570): `s` in the loop is a new local
# (with the soft-scope warning), read before it is assigned.
s = 1
for i in 1:2
  s = s + i
end
print(s)
