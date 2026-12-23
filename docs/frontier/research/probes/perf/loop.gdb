set $i=0
while $i<400
 thread apply all bt 40
 continue
 set $i=$i+1
end
