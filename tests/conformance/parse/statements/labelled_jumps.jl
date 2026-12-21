for i in 1:3
    break
    continue
    break outer
    continue outer
    break outer x
    break outer x + 1
    break outer(x)
    break $l
    break var"l"
    break 1
    continue outer x
    break (x)
end
@label outer for j in 1:2
    break outer
end
f(break outer)
x ? break : y
x ? continue : y
x ? return : y
x ? return 1 : y
[return]
(return; 1)
