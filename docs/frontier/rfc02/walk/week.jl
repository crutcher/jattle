# The warmest day of the week, from a thermometer that is read once a day.
mutable struct Reading
    day
    degrees
end

highs = (19, 24, 31, 28, 22, 25, 21)

# Takes a day's reading. One Reading is enough: it is filled again each day.
function read!(r, day)
    r.day = day
    r.degrees = highs[day]
end

function report()
    today = Reading(0, 0)
    read!(today, 1)
    warmest = today
    total = today.degrees
    for day in 2:7
        read!(today, day)
        total = total + today.degrees
        if today.degrees > warmest.degrees
            warmest = today
        end
    end
    println("mean high: ", total / 7)
    println("warmest:   day ", warmest.day, ", ", warmest.degrees, " degrees")
end

report()
