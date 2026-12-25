# One character minus another (#1643): the first one's InvalidCharError, a lead byte cut short.
println('a' - 'b')
println('\xc0' - '\xe2\x82')
