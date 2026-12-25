#!/bin/bash
# A PreToolUse hook on Bash (#1745, the maintainer's answer of 2026-12-25): refuses three things the
# agent brief forbids, which agents kept doing anyway.
# - `git stash` in any form: the stash stack is shared by every worktree, so one agent's stash can be
#   popped by another.
# - `git reset --soft|--hard|--mixed` onto `origin/main`, `origin/HEAD` or `@{u}`: origin/main moves
#   whenever any agent fetches, so the reset silently reverts work merged meanwhile (three times on
#   2026-12-24, each caught before merge).
# - a foreground `sleep N` with N over 60 seconds: polling by sleep cost 6.8 agent-hours on
#   2026-12-24. A background command notifies when it exits.
#
# Reads the hook's JSON on standard input; prints a deny decision, or nothing.
main() {
  local input cmd bg
  input=$(cat)
  cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
  bg=$(jq -r '.tool_input.run_in_background // false' <<<"$input")
  [ -n "$cmd" ] || return 0
  # A command word, after any leading `(`, assignments, and sudo/nohup/nice/exec/timeout N.
  local lead='^[[:space:](]*(((sudo|nohup|nice|exec)[[:space:]]+)|(timeout[[:space:]]+[0-9.]+[smh]?[[:space:]]+)|([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+))*([^[:space:]]*/)?'
  # `git` with any global options (-C DIR, -c K=V, --no-pager ...) before its subcommand.
  local git="${lead}git([[:space:]]+(-C[[:space:]]+[^[:space:]]+|-c[[:space:]]+[^[:space:]]+|--[a-z-]+(=[^[:space:]]+)?))*[[:space:]]+"
  local reason=""
  while IFS= read -r part; do
    if [[ "$part" =~ ${git}stash([[:space:]]|$) ]]; then
      reason="git stash is shared by every worktree, so another agent can pop your entry (AGENTS.md). Set work aside with a WIP commit on your own branch instead, and amend or reset it away later."
    elif [[ "$part" =~ ${git}reset([[:space:]].*)?[[:space:]](origin/main|origin/HEAD|@\{u\}|@\{upstream\})([[:space:]]|$) ]]; then
      reason="A reset onto origin/main (or @{u}) silently reverts whatever merged since your branch was cut, because origin/main moves on every fetch. Use git rebase origin/main, or reset onto a commit hash you have checked."
    elif [[ "$bg" != "true" && "$part" =~ ${lead}sleep[[:space:]]+([0-9]+)(\.[0-9]+)?([smhd]?)([[:space:]]|$) ]]; then
      local n u
      [[ "$part" =~ sleep[[:space:]]+([0-9]+)(\.[0-9]+)?([smhd]?) ]]
      n=${BASH_REMATCH[1]}; u=${BASH_REMATCH[3]}
      case "$u" in m) n=$((n * 60)) ;; h) n=$((n * 3600)) ;; d) n=$((n * 86400)) ;; esac
      if [ "$n" -gt 60 ]; then
        reason="A foreground sleep over 60 s polls (#1745: 13% of agent time on 2026-12-24). Run the thing you are waiting for with run_in_background, which notifies you when it exits, or use Monitor with an until-loop."
      fi
    fi
  done < <(printf '%s\n' "$cmd" | sed -E 's/(;|&&|\|\||\||\$\(|`)/\n/g')
  [ -n "$reason" ] || return 0
  jq -n --arg r "$reason" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}
main "$@"
