# The session I wish I had (written before any code)

`week.jl` reads a thermometer once a day and prints the mean and the warmest day. It says the warmest day had 21 degrees, in a week whose mean is 24. Every line of it looks right.

```
$ verne walk week.jl
week.jl, 30 lines. `help` lists the commands.
step 0, line 7, at the top
  > 7  highs = (19, 24, 31, 28, 22, 25, 21)

(walk) end
The run ended. It printed:
    mean high: 24.285714285714285
    warmest:   day 7, 21 degrees

(walk) back
step 55, line 27, in report()
  > 27      println("warmest:   day ", warmest.day, ", ", warmest.degrees, " degrees")
    today = Reading(7, 21)  object 1
    warmest = the same object 1
    total = 170

(walk) who wrote warmest.degrees
Line 12, in read!(r, day = 7): degrees went from 25 to 21.
step 50, line 12, in read!(object 1, 7), called from line 20 of report()
  > 12      r.degrees = highs[day]
    r = Reading(7, 25)  object 1

(walk) out
...
```

`read!` was asked to fill `today`, and it filled `warmest`: they are one object. The bug is line 17, `warmest = today`.

```
(walk) when warmest changed
Line 23, in report(): warmest went from ...
```

Then `save`, and in another terminal `verne walk --paste LINE`: the same step, the same locals, and `end` prints the same two lines.

What the session needs: lines, locals by name, one name for one object wherever it is seen, the last write to a field of an *object* and not of a variable, a caller's line, and steps back.
