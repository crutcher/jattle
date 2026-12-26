#!/usr/bin/env bash
# Tests of tools/shell/guard_restore.sh, the hook that refuses `git checkout -- PATH` and
# `git restore PATH` over uncommitted changes, on a temporary repository and a git worktree of it. The
# guard always runs from the repository's main checkout, as the hook does in a session whose agents
# work in pool worktrees (#2392, spill 068): before the fix, `cd WORKTREE && git checkout -- P` with P
# dirty only in the worktree was allowed. The presubmit's static checks run it.
#
#   tools/shell/guard_restore_test.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GUARD="$ROOT/tools/shell/guard_restore.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# The main checkout, clean, and a worktree of it whose a.txt is modified and new.txt untracked.
MAIN="$WORK/main" WT="$WORK/wt" ELSE="$WORK/elsewhere"
mkdir -p "$MAIN/sub" "$ELSE"
git -C "$MAIN" init -q -b main
git -C "$MAIN" -c user.name=t -c user.email=t@t commit -q --allow-empty -m root
echo a > "$MAIN/a.txt"; echo b > "$MAIN/sub/b.txt"
git -C "$MAIN" add a.txt sub/b.txt
git -C "$MAIN" -c user.name=t -c user.email=t@t commit -q -m files
git -C "$MAIN" worktree add -q "$WT" -b wt
echo changed > "$WT/a.txt"
echo new > "$WT/new.txt"
echo changed > "$WT/sub/b.txt"

fails=0
# expect deny|allow 'COMMAND' [CWD]: the guard, run from $MAIN, on a hook JSON with that command (and
# that `cwd`, if given).
expect() {
  local want=$1 cmd=$2 cwd=${3:-} json out got
  if [ -n "$cwd" ]; then
    json=$(jq -n --arg c "$cmd" --arg d "$cwd" '{tool_input: {command: $c}, cwd: $d}')
  else
    json=$(jq -n --arg c "$cmd" '{tool_input: {command: $c}}')
  fi
  out=$(cd "$MAIN" && printf '%s' "$json" | "$GUARD")
  if [[ "$out" == *'"permissionDecision": "deny"'* ]]; then got=deny; else got=allow; fi
  if [ "$got" = "$want" ]; then
    echo "ok   $want: $cmd${cwd:+ (cwd $cwd)}"
  else
    echo "FAIL want $want, got $got: $cmd${cwd:+ (cwd $cwd)}"
    [ -z "$out" ] || echo "     $out"
    fails=$((fails + 1))
  fi
}

# The miss: the command cd's into the worktree, where the file is dirty; the main checkout is clean.
expect deny  "cd $WT && git checkout -- a.txt"
expect deny  "cd $WT && git checkout -q -- new.txt"
expect deny  "cd $WT; git restore a.txt"
expect deny  "cd '$WT' && git checkout HEAD -- sub"
expect deny  "(cd \"$WT\" && git checkout -- .)"
expect deny  "cd $WORK && cd wt && git checkout -- a.txt"
expect deny  "cd $WT/sub && git checkout -- b.txt"
expect deny  "pushd $WT >/dev/null && git checkout -- a.txt"
# git -C, alone, more than once, and after a cd.
expect deny  "git -C $WT checkout -- a.txt"
expect deny  "git -C $WORK -C wt restore --worktree sub/b.txt"
expect deny  "cd $WORK && git -C wt checkout -- a.txt"
expect deny  "git --no-pager -c core.quotepath=off -C $WT checkout -- a.txt"
# The hook JSON's cwd.
expect deny  "git checkout -- a.txt" "$WT"
expect deny  "git checkout -- b.txt" "$WT/sub"
expect allow "git checkout -- a.txt" "$ELSE"
# Clean where the command runs: allowed, whatever the other checkout holds.
expect allow "cd $MAIN && git checkout -- a.txt"
expect allow "git checkout -- a.txt"
expect allow "cd $WT && git checkout -- does-not-exist.txt"
expect allow "cd $WT && git checkout main"
expect allow "cd $WT && git restore --staged a.txt"
expect deny  "cd $WT && git restore --staged --worktree a.txt"
expect allow "cd $WT && git status -- a.txt"
# A later cd moves only the parts after it.
expect allow "cd $WT && git status && cd $MAIN && git checkout -- a.txt"
expect deny  "cd $MAIN && git status; cd $WT && git checkout -- a.txt"
# Fail safe: a cd it can't work out goes back to where it started (the old behaviour), and a -C it
# can't work out leaves the command unchecked (as the old guard did).
expect allow "cd \$WT && git checkout -- a.txt"
expect allow "cd $WORK/missing && git checkout -- a.txt"
expect deny  "cd \$WT && git checkout -- a.txt" "$WT"
expect allow "git -C \$WT checkout -- a.txt"
# Not a restore at all.
expect allow "cd $WT && ls"
expect allow ""

# The main checkout itself, dirty: what the guard always refused, it still refuses.
echo changed > "$MAIN/a.txt"
expect deny  "git checkout -- a.txt"
expect deny  "git restore a.txt"
expect allow "cd $WORK/missing; git status"

if [ $fails -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
