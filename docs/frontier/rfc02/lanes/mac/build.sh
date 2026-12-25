#!/bin/bash
# build.sh: the engine on the Mac.
cd "$(dirname "$0")/.."; mac/sync.sh engine mac; mac/on.sh 'cd engine && ./build.sh native 2>&1 | grep -E "^error" -A9 | head -40; PROF=1 ./build.sh native > /dev/null 2>&1; [ -f ../mac/c/clock.dylib ] || cc -O2 -shared -o ../mac/c/clock.dylib ../mac/c/mac_clock.c'
