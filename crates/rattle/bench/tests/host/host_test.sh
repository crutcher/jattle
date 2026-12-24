#!/bin/bash
# Runs bench_host in each way that a benchmark program can be called, and checks what its host did:
# host_test.sh PROGRAM. Every bound on a time holds on a busy machine too: a sleep never ends early,
# and the timings of a run can't add up to more than the run.
set -euo pipefail
program=$PWD/$1
work=${TEST_TMPDIR:-$(mktemp -d)}
cd "$work"
bad=0

fail() {
  echo "error: $1" >&2
  bad=1
}

# is WHAT WANT GOT
is() {
  [ "$2" = "$3" ] || fail "$1: want '$2', got '$3'"
}

# run ARGUMENTS..: leaves the program's standard output in out, its standard error in err, and its status in $status.
run() {
  status=0
  "$program" "$@" > out 2> err || status=$?
}

# ends NAME STATUS MESSAGE ARGUMENTS..: the program ends so, with nothing on standard output.
ends() {
  local name=$1 want=$2 message=$3
  shift 3
  run "$@"
  is "$name: status" "$want" "$status"
  is "$name: standard output" "" "$(cat out)"
  is "$name: standard error" "$message" "$(cat err)"
}

# Milliseconds since the machine started, which no change of its date moves.
uptime_ms() {
  awk '{ printf "%d", $1 * 1000 }' /proc/uptime
}

# ---- What ends before anything is timed

usage="usage: [--against REPORT]. The report goes to standard output."
ends "one wrong argument" 2 "$usage" --help
ends "--against and no file" 2 "$usage" --against
ends "an argument too many" 2 "$usage" --against a b
ends "a file that isn't there" 1 "error: the report to compare with can't be read" --against missing.tsv
ends "a folder" 1 "error: the report to compare with can't be read" --against .
printf 'not a report\n' > other.tsv
ends "a file that isn't a report" 1 "error: the report to compare with isn't one that this version writes" \
  --against other.tsv
status=0
"$program" --help 2> /dev/full || status=$?
is "a message that can't be written: status" 1 "$status"

# A file that may have 1024 bytes, and has room for all of the message but its last byte: Linux takes that much,
# and refuses the rest.
head -c $((1024 - ${#usage})) /dev/zero > full
status=0
(trap '' XFSZ; ulimit -f 1; exec "$program" --help 2>> full) || status=$?
is "a message of which one byte can't be written: status" 1 "$status"
is "a message of which one byte can't be written: the rest" "$usage" "$(tail -c ${#usage} full)"

# ---- A run, by the real clock

before=$(uptime_ms)
run
after=$(uptime_ms)
is "a run: status" 0 "$status"
is "a run: the report's first line" "bench 1" "$(head -n 1 out)"
is "a run: the report's names" "sleep/1000us sleep/300us" "$(tail -n +2 out | cut -f 1 | paste -sd ' ')"
is "a run: the table's names" "sleep/1000us sleep/300us noise" "$(cut -d : -f 1 err | paste -sd ' ')"

# Times are in picoseconds. A sleep of 1000 us is long enough to be timed by itself, and four of 300 us are.
awk -F '\t' '
  function wrong(what) { print "error: " what ": " $0 > "/dev/stderr"; bad = 1 }
  NR == 1 { next }
  $3 > $4 || $4 > $5 { wrong("low, median and high are out of order") }
  $1 == "sleep/1000us" && ($2 != 0 || $3 < 1000000000) { wrong("a sleep of 1000 us took less") }
  $1 == "sleep/300us" && ($2 > 2 || $3 < 300000000) { wrong("a sleep of 300 us took less") }
  END { exit bad }
' out || bad=1

# 21 of a benchmark's 41 timings took its median or more, and they came one after another.
awk -F '\t' -v most="$((after - before + 20))" '
  NR > 1 { sum += 21 * $4 * 2 ^ $2 / 1e9 }
  END { if (sum > most) { print "error: timings of " sum " ms in a run of " most " ms" > "/dev/stderr"; exit 1 } }
' out || bad=1

# ---- A run against a report

printf 'bench 1\nsleep/1000us\t0\t5000000000\t5000000000\t5000000000\tsteady\n' > old.tsv
run --against "$work/old.tsv"
is "a comparison: status" 0 "$status"
is "a comparison: the report's lines" 3 "$(wc -l < out)"
grep -q '^sleep/1000us: .* from 5000000\.000 ns$' err || fail "the table doesn't compare with the report: $(cat err)"
grep -q '^sleep/300us: .*, new$' err || fail "a benchmark that the report lacks isn't new: $(cat err)"

status=0
"$program" > /dev/full 2> err || status=$?
is "a report that can't be written: status" 1 "$status"
is "a report that can't be written: standard error" "" "$(cat err)"

[ $bad = 0 ] || exit 1
echo "the host does what it is asked to"
