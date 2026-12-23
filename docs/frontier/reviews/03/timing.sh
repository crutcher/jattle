#!/bin/bash
# RFC 03 review: spike 1's rebuild times, three runs per variant, on a quiet machine.
set -u
W=$(git rev-parse --show-toplevel)
SP=${SP:-$(mktemp -d)}   # scratch space for logs and the saved spec
cd $W
P=crates/verne/eval/specs/Process.antt
T="//crates/verne/eval //crates/verne/lower //crates/verne/cli"
build() { nice -n 19 taskset -c 16-31 bazel build --jobs=4 $T > $SP/timing_build.log 2>&1; echo $?; }
run_variant() {
  local name=$1
  cp $P $SP/Process.saved
  echo "== $name priming: exit $(build)"
  for i in 1 2 3; do
    echo "-- run $i $(date +%T) $(uptime | sed 's/.*load/load/') servers=$(pgrep -fc A-server.jar) avail=$(free -g | awk '/Mem/{print $7}')G"
    echo "-- timing comment $name $i $(date +%s%N)" >> $P
    local s=$(date +%s.%N); local e=$(build); local f=$(date +%s.%N)
    echo "   $name run $i: exit $e, $(echo "$f - $s" | bc) s"
    cp $SP/Process.saved $P
  done
}
echo "start $(date)"
run_variant base
git cherry-pick -n 63d6fb9 >/dev/null && run_variant barrier
git restore --source=HEAD --staged --worktree crates
git show fda7025 -- crates | git apply && run_variant update_syntax
git restore --source=HEAD --staged --worktree crates
echo "status: $(git status --short crates | wc -l) changed files under crates"
echo "end $(date)"
bazel shutdown
