#!/usr/bin/env bash
# Tests of tools/shell/guard_git_sleep.sh, the hook that refuses `git stash`, `git reset` onto
# origin/main or @{u}, and a foreground `sleep` over 60 s. Since #2398 it judges only the command's
# code: a quoted heredoc's body and a single-quoted string are data, so a PR body that names those
# commands in backticks is let through, while `$(…)` and backticks in a double-quoted string or an
# unquoted heredoc still run, and are still judged. The presubmit's static checks run it.
#
#   tools/shell/guard_git_sleep_test.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GUARD="$ROOT/tools/shell/guard_git_sleep.sh"
BT='`'

fails=0
# expect deny|allow 'COMMAND' [bg]: the guard on a hook JSON with that command (run in the background
# if `bg` is given).
expect() {
  local want=$1 cmd=$2 bg=${3:+true} json out got
  json=$(jq -n --arg c "$cmd" --argjson b "${bg:-false}" '{tool_input: {command: $c, run_in_background: $b}}')
  out=$(printf '%s' "$json" | "$GUARD")
  if [[ "$out" == *'"permissionDecision": "deny"'* ]]; then got=deny; else got=allow; fi
  local shown=${cmd//$'\n'/⏎}
  if [ "$got" = "$want" ]; then
    echo "ok   $want: $shown"
  else
    echo "FAIL want $want, got $got: $shown"
    [ -z "$out" ] || echo "     $out"
    fails=$((fails + 1))
  fi
}

# What it always refused, it still refuses.
expect deny  "git stash"
expect deny  "git stash pop"
expect deny  "cd /tmp && git -C . stash list"
expect deny  "git --no-pager stash show"
expect deny  "git reset --hard origin/main"
expect deny  "git fetch; git reset --soft @{u}"
expect deny  "sleep 120"
expect deny  "sleep 2m && ls"
expect allow "sleep 120" bg
expect allow "sleep 30"
expect allow "git status"
expect allow "git reset --soft abc123"
expect allow ""

# The bug (#2398): a quoted heredoc's body is data, whatever it names.
expect allow "gh pr create --title t --body \"\$(cat <<'EOF'
Never run ${BT}git stash${BT}: its list is shared.
Don't ${BT}git reset --hard origin/main${BT}; don't ${BT}sleep 300${BT} either.
EOF
)\""
expect allow "gh issue comment 1 --body-file - <<'EOF'
- ${BT}git stash pop${BT} can apply another agent's entry
- sleep 600; git stash
EOF"
expect allow "cat <<\"EOF\" > notes.txt
${BT}git stash${BT}
EOF"
expect allow "cat <<\\EOF
${BT}git stash${BT}
EOF"
expect allow "cat <<-'EOF'
	${BT}git stash${BT}
	EOF"
expect allow "cat <<'A' <<'B'
${BT}git stash${BT}
A
${BT}sleep 900${BT}
B"
expect allow "git add . && git commit -q -F - <<'EOF' && git push
tools: never ${BT}git stash${BT} (#2398)
EOF"
expect allow "gh pr create --title \"Don't stash\" --body \"\$(cat <<'EOF'
${BT}git stash${BT}
EOF
)\""
# A single-quoted string is data.
expect allow "gh pr comment 5 --body 'Use a WIP commit, never ${BT}git stash${BT}; and no ${BT}sleep 120${BT}.'"
expect allow "git commit -m 'guard: allow \$(git stash) in text'"
expect allow "echo \$'it\\'s ${BT}git stash${BT}'"
# A comment is not run.
expect allow "ls # don't ${BT}git stash${BT}"
expect allow "# it's not ${BT}git stash${BT}
ls"

# Code is still judged: after the heredoc, around the string, and in substitutions.
expect deny  "cat <<'EOF'
${BT}git stash${BT}
EOF
git stash"
expect deny  "cat <<'EOF' && git stash
text
EOF"
expect deny  "echo 'a' && git stash"
expect deny  "echo 'a'; sleep 100"
expect deny  "git 'stash'"
expect deny  "git reset --hard 'origin/main'"
# $(…) and backticks in a double-quoted string run.
expect deny  "echo \"\$(git stash)\""
expect deny  "gh pr create --body \"see ${BT}git stash${BT}\""
expect deny  "echo \"x \$(cd a && git stash list) y\""
expect deny  "echo \"it's \$(sleep 100)\""
# So do those in an unquoted heredoc.
expect deny  "cat <<EOF
\$(git stash)
EOF"
expect deny  "cat <<EOF
${BT}git stash${BT}
EOF"
# A quoted string inside a substitution: data again.
expect allow "echo \"\$(echo 'it is ${BT}git stash${BT}')\""

# Fail safe: a command that could run the quoted text is judged whole, as before.
expect deny  "bash -c 'cd x; git stash'"
expect deny  "bash <<'EOF'
git stash
EOF"
expect deny  "cat <<'EOF' | sh
git stash
EOF"
expect deny  "ssh host 'cd x; sleep 100'"
expect deny  "eval 'cd x && git stash'"
# So is one that doesn't scan: an unterminated quote or heredoc.
expect deny  "echo 'a; git stash"
expect deny  "cat <<'EOF'
${BT}git stash${BT}"
expect deny  "echo \"\$(git stash"

if [ $fails -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi
echo "all passed"
