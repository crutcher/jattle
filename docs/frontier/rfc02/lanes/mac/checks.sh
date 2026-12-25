#!/bin/bash
# checks.sh: the 30 and all small tests against Julia. Prints what isn't "same bits", and how many are. Expected: Endless Writes Before Tell Text QuickSort Same Shape Shifted give up.
cd "$(dirname "$0")/.."; mac/sync.sh tr set
(OUT=.mini4 H=3 W=200 mac/all.sh set/mini4.jl Apart Same Shape ReadTwice Shifted; OUT=.mini3 H=3 W=200 TRACE=1 mac/all.sh set/mini3.jl; H=2 W=200 mac/all.sh set/set.jl; OUT=.mini H=2 W=250 mac/all.sh set/mini.jl Exp Pow4 PowF Log Tanh Swap Reverse SwapRows; OUT=.mini2 H=2 W=200 mac/all.sh set/mini2.jl) | grep -v '^$' | awk '/same bits/{n++; next} {print substr($0,1,180)} END{print n" same bits"}'
