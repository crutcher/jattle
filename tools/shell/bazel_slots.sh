#!/usr/bin/env bash
# The Bazel gate's machine-wide slot count (tools/bazel), shown, set, or governed by memory use.
#
#   tools/shell/bazel_slots.sh show          the count, the busy slots, and memory in use
#   tools/shell/bazel_slots.sh set N         set the count (1 to 16); waiting builds see it within 2 s
#   tools/shell/bazel_slots.sh govern [--max N] [--high PCT] [--low PCT] [--every SECONDS] [--settle K]
#
# `govern` raises the count one slot at a time while every slot is busy and memory in use (total
# less available) is under --low (default 50%), waiting --settle checks (default 6) after each raise
# for the new build to grow; and lowers it one slot per check while memory in use is at or over
# --high (default 75%). It never goes past --max (default 8) or under 1. A lowered count stops no
# running build: new builds wait until enough have finished. It logs each change with the memory
# reading. Run it in the background; stop it with tools/shell/stop.sh -f bazel_slots.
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

case "${1:-show}" in
    show)
        echo "slots $(count), busy $(busy), memory in use $(used_pct)%"
        ;;
    set)
        set_count "${2:?usage: bazel_slots.sh set N}"
        echo "slots $(count)"
        ;;
    govern)
        shift
        max=8 high=75 low=50 every=30 settle=6
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --max) max="$2"; shift 2 ;;
                --high) high="$2"; shift 2 ;;
                --low) low="$2"; shift 2 ;;
                --every) every="$2"; shift 2 ;;
                --settle) settle="$2"; shift 2 ;;
                *) echo "bazel_slots.sh: unknown option $1" >&2; exit 2 ;;
            esac
        done
        wait_left=0
        echo "$(date +%T) govern: slots $(count), max $max, back off at ${high}%, raise under ${low}%"
        while true; do
            n="$(count)" b="$(busy)" u="$(used_pct)"
            if ((u >= high && n > 1)); then
                set_count $((n - 1))
                echo "$(date +%T) memory ${u}% >= ${high}%: slots $n -> $((n - 1)) (busy $b)"
                wait_left="$settle"
            elif ((wait_left > 0)); then
                wait_left=$((wait_left - 1))
            elif ((b >= n && u < low && n < max)); then
                set_count $((n + 1))
                echo "$(date +%T) all $n slots busy, memory ${u}%: slots $n -> $((n + 1))"
                wait_left="$settle"
            fi
            sleep "$every"
        done
        ;;
    *)
        sed -n '2,12p' "$0"
        exit 2
        ;;
esac
