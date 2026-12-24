#!/bin/bash
# A PreToolUse hook on Bash (#1390): refuses `pkill` and `killall -r`. `pkill -f PATTERN` matches the
# shell that runs it, whose command line holds the pattern, and kills it; it did so ten times despite
# docs/PITFALLS.md's entry. The refusal names the tool to use instead, tools/shell/stop.sh, which
# leaves its own shell alone.
#
# Reads the hook's JSON on standard input; prints a deny decision, or nothing.
main() {
  local cmd
  cmd=$(jq -r '.tool_input.command // empty')
  [ -n "$cmd" ] || return 0
  # A command word, after any leading `(`, assignments, and sudo/nohup/nice/exec/timeout N.
  local lead='^[[:space:](]*(((sudo|nohup|nice|exec)[[:space:]]+)|(timeout[[:space:]]+[0-9.]+[smh]?[[:space:]]+)|([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+))*([^[:space:]]*/)?'
  local hit=""
  while IFS= read -r part; do
    if [[ "$part" =~ ${lead}pkill([[:space:]]|$) ]] ||
       [[ "$part" =~ ${lead}killall[[:space:]]+(.*[[:space:]])?-[a-zA-Z]*r ]]; then
      hit=1
    fi
  done < <(printf '%s\n' "$cmd" | sed -E 's/(;|&&|\|\||\||\$\(|`)/\n/g')
  [ -n "$hit" ] || return 0
  local reason="pkill (and killall -r) can match and kill the shell running this command (docs/PITFALLS.md). Use tools/shell/stop.sh NAME, or tools/shell/stop.sh -f PATTERN, which never matches its own shell; or kill a process you started by its PID."
  jq -n --arg r "$reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}
main "$@"
