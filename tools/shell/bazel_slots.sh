#!/usr/bin/env bash
# The Bazel gate's machine-wide slot count (tools/bazel), shown, set, or governed by memory and load.
#
#   tools/shell/bazel_slots.sh show          the count, the busy slots, memory in use and load
#   tools/shell/bazel_slots.sh set N         set the count (1 to 16); waiting builds see it within 2 s
#   tools/shell/bazel_slots.sh govern [--max N] [--high PCT] [--low PCT] [--load-high L] [--load-low L]
#                                     [--every SECONDS] [--settle K]
#
# `govern` titrates the count against memory and CPU. It lowers the count one slot per check while
# memory in use (total less available) is at or over --high (default 75%), or the 1-minute load
# average is at or over --load-high (default 64). It raises it one slot at a time only while every
# slot is busy, memory in use is under --low (default 50%), and the 1- and 5-minute load averages are
# under --load-low (default 48), then waits --settle checks (default 6) for the new build to grow.
# It never goes past --max (default 8) or under 1. A lowered count stops no running build: new
# builds wait until enough have finished. It logs each change with its readings. Run it in the
# background; stop it with tools/shell/stop.sh -f bazel_slots.
set -euo pipefail

dir="${VERNE_BAZEL_SLOT_DIR:-$HOME/.cache/verne/bazel-slots}"
mkdir -p "$dir"

count() {
    local n=""
    if [[ -r "$dir/slots" ]]; then n="$(tr -dc 0-9 < "$dir/slots")"; fi
    echo "${n:-2}"
}

busy() {
    local n=0 i
    for ((i = 0; i < 16; i++)); do
        [[ -e "$dir/slot.$i" ]] || continue
        flock -n "$dir/slot.$i" true 2>/dev/null || n=$((n + 1))
    done
    echo "$n"
}

used_pct() {
    awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {printf "%d\n", (t - a) * 100 / t}' /proc/meminfo
}

set_count() {
    local n="$1"
    ((n >= 1 && n <= 16)) || { echo "bazel_slots.sh: the count must be 1 to 16" >&2; exit 2; }
    echo "$n" > "$dir/slots.tmp" && mv "$dir/slots.tmp" "$dir/slots"
}

load() { # the 1- and 5-minute load averages, as whole numbers
    awk '{printf "%d %d\n", $1, $2}' /proc/loadavg
}

case "${1:-show}" in
    show)
        read -r l1 l5 < <(load)
        echo "slots $(count), busy $(busy), memory in use $(used_pct)%, load $l1 (1 min) $l5 (5 min)"
        ;;
    set)
        set_count "${2:?usage: bazel_slots.sh set N}"
        echo "slots $(count)"
        ;;
    govern)
        shift
        max=8 high=75 low=50 lhigh=64 llow=48 every=30 settle=6
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --max) max="$2"; shift 2 ;;
                --high) high="$2"; shift 2 ;;
                --low) low="$2"; shift 2 ;;
                --load-high) lhigh="$2"; shift 2 ;;
                --load-low) llow="$2"; shift 2 ;;
                --every) every="$2"; shift 2 ;;
                --settle) settle="$2"; shift 2 ;;
                *) echo "bazel_slots.sh: unknown option $1" >&2; exit 2 ;;
            esac
        done
        wait_left=0
        echo "$(date +%T) govern: slots $(count), max $max; back off at memory ${high}% or load $lhigh; raise under memory ${low}% and load $llow"
        while true; do
            n="$(count)" b="$(busy)" u="$(used_pct)"
            read -r l1 l5 < <(load)
            if (((u >= high || l1 >= lhigh) && n > 1)); then
                set_count $((n - 1))
                echo "$(date +%T) memory ${u}%, load $l1: over a limit; slots $n -> $((n - 1)) (busy $b)"
                wait_left="$settle"
            elif ((wait_left > 0)); then
                wait_left=$((wait_left - 1))
            elif ((b >= n && u < low && l1 < llow && l5 < llow && n < max)); then
                set_count $((n + 1))
                echo "$(date +%T) all $n slots busy, memory ${u}%, load $l1/$l5: slots $n -> $((n + 1))"
                wait_left="$settle"
            fi
            sleep "$every"
        done
        ;;
    *)
        sed -n '2,16p' "$0"
        exit 2
        ;;
esac
