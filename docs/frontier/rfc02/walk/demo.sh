#!/bin/bash
# Makes session.txt, a real session with the bug in week.jl, and week.html, the same walk as a page.
set -euo pipefail
cd "$(dirname "$0")"
PATH=$PWD:$PATH
say() { echo; echo "\$ $*"; }
{
  echo '$ verne walk week.jl'
  printf '%s\n' end 'who wrote warmest.degrees' callers 'back out' 'when warmest changed' next 'print warmest === today' 'goto 43' save q | verne walk week.jl | tee /tmp/walk-session.$$
  line=$(grep -o '^walk1:.*' /tmp/walk-session.$$)
  rm /tmp/walk-session.$$
  say "verne walk --paste walk1:...    # in another terminal: the ${#line} characters above"
  printf '%s\n' callers 'back into' next next end q | verne walk --paste "$line"
} > session.txt
verne walk --page week.html week.jl "This program reads a thermometer once a day, and prints the mean and the warmest day of the week. It says that the warmest day had 21 degrees. The mean was 24, so that can't be, and yet each line looks right. The run is stopped at its last line: click the field “degrees” to see who wrote it."
wc -c week.html session.txt
