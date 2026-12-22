#!/bin/bash
# Stops the processes with a given name, never the shell that asks (spill 013): `pkill -f PATTERN`
# matched its own shell, whose command line holds the pattern, nine times, killing the rest of the call.
#
#   tools/shell/stop.sh NAME [SIGNAL]   stop each process whose name is exactly NAME (as `pgrep -x`
#                                       sees it: julia, bazel, verne), TERM unless SIGNAL is given
#   tools/shell/stop.sh -f PATTERN [SIGNAL]   match whole command lines, as `pkill -f` does, but
#                                       skip this script, its shell and their parents
#
# It prints each process it signals, and exits 0 whether or not there was one.
set -uo pipefail
full=no
if [ "${1:-}" = -f ]; then full=yes; shift; fi
name=${1:?usage: tools/shell/stop.sh [-f] NAME [SIGNAL]}
sig=${2:-TERM}
# This script, and the shells above it, which a command-line match would otherwise find.
skip=" $$ $PPID "
p=$PPID
while [ -n "$p" ] && [ "$p" != 1 ] && [ "$p" != 0 ]; do
  p=$(ps -o ppid= -p "$p" 2> /dev/null | tr -d ' ')
  skip="$skip$p "
done
if [ $full = yes ]; then pids=$(pgrep -f -- "$name" 2> /dev/null || true); else pids=$(pgrep -x -- "$name" 2> /dev/null || true); fi
for pid in $pids; do
  case "$skip" in *" $pid "*) continue ;; esac
  args=$(ps -o args= -p "$pid" 2> /dev/null) || continue   # gone already, as pgrep's own subshell is
  [ -n "$args" ] || continue
  echo "stopping $pid: ${args:0:100}"
  kill -s "$sig" "$pid" 2> /dev/null || true
done
exit 0
