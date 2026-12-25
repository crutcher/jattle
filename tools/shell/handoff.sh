#!/usr/bin/env bash
# Put pull requests into Handoff (FLOW.md#handoff): the `handoff` label, Status "Handoff" in the Verne
# schedule project, and a `**Handed off** #A, #B` claim comment (RFC #1459) on each open issue the PRs
# close or name in their titles, so that the claim's thread records where the work went. An agent runs
# it on its own PRs before reporting its work done.
#
# Each PR's line says whether GitHub can merge it into its base, and a PR that conflicts gets a warning:
# a PR handed off in conflict waits in Handoff until someone notices (#1845 did, on two table rows).
# The hand-off goes ahead all the same, and the exit status is unchanged.
#
#   tools/shell/handoff.sh [--agent REF] PR [PR...]
#
# REF is the agent, `<login>/<ref>` or a ref alone (the account's), as for `schedule.py claim`; default
# $VERNE_AGENT. With neither, the comment names no agent, and it ends whichever claim holds the issue.
# An account that can't write project #4 (a contributor's: #1459 gives them no project access) gets
# the label alone, with a note: the coordinator's `schedule.py sync` sets Status Handoff from the label.
# Options are looked up by name, so renaming or reordering the project's Status options is safe.
#
# It works with any `gh` from 2.46 (the version Ubuntu ships) on: a PR's closing issues come from the
# GraphQL API, since `gh pr view --json closingIssuesReferences` needs a newer `gh` (#1526).
#
# Test seams (tools/shell/handoff_test.sh): HANDOFF_FAKE_NO_PROJECT=1 makes every `gh project` call fail
# as it does for an account without project access; HANDOFF_PAUSE is the seconds after each write (1).
set -euo pipefail
usage() { sed -n '11,11p' "$0" | sed 's/^#   //' >&2; exit 2; }
REPO=crutcher/verne OWNER=crutcher NUMBER=4
SCHEDULE_DIR="$(cd "$(dirname "$0")/../python" && pwd)"
PAUSE=${HANDOFF_PAUSE:-1}
AGENT=${VERNE_AGENT:-}
while [ $# -gt 0 ]; do
  case "$1" in
    --agent) [ $# -ge 2 ] || usage; AGENT=$2; shift 2 ;;
    --agent=*) AGENT=${1#--agent=}; shift ;;
    -h|--help) usage ;;
    -*) echo "handoff.sh: unknown option $1" >&2; usage ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || usage

# `gh project`, or with the seam set, the failure an account without project access gets.
project_gh() {
  if [ "${HANDOFF_FAKE_NO_PROJECT:-}" = 1 ]; then
    echo "GraphQL: Resource not accessible by user (updateProjectV2ItemFieldValue) [HANDOFF_FAKE_NO_PROJECT=1]" >&2
    return 1
  fi
  gh project "$@"
}

ERR=$(mktemp)
trap 'rm -f "$ERR"' EXIT
PROJECT_OK=yes
# Switches to the label alone, once, saying why: `gh project`'s error is in $ERR.
label_only() {
  [ $PROJECT_OK = yes ] || return 0
  PROJECT_OK=no
  echo "handoff.sh: this account can't write the schedule project (#$NUMBER of $OWNER): $(tr '\n' ' ' < "$ERR")" >&2
  echo "handoff.sh: falling back to the \`handoff\` label alone. The coordinator's \`schedule.py sync\` sets" \
       "Status Handoff from the label at the next plan step (RFC #1459)." >&2
}

if PROJECT=$(project_gh view $NUMBER --owner $OWNER --format json --jq .id 2> "$ERR") \
   && FIELDS=$(project_gh field-list $NUMBER --owner $OWNER --format json \
     --jq '.fields[] | select(.name=="Status") | "\(.id) \([.options[] | select(.name|ascii_downcase=="handoff") | .id][0] // "")"' \
     2> "$ERR"); then
  read -r FIELD OPTION <<< "$FIELDS"
  [ -n "${OPTION:-}" ] || { echo "handoff.sh: the project has no Status option named Handoff" >&2; exit 1; }
else
  label_only
fi

# A PR's number, URL, mergeable state and base, closing issues and title, as three lines:
# "N URL STATE BASE" (STATE is GitHub's MERGEABLE, CONFLICTING or UNKNOWN), the issues, the title. A PR is
# given as gh takes it (a number, a URL or a branch); its closing issues come from the GraphQL API, which
# every gh can ask (`gh pr view --json closingIssuesReferences` fails before gh 2.47 or so, #1526).
pr_info() {
  local n
  n=$(gh pr view "$1" -R $REPO --json number --jq .number)
  gh api graphql -F n="$n" -f owner="${REPO%/*}" -f name="${REPO#*/}" \
    -f query='query($owner: String!, $name: String!, $n: Int!) { repository(owner: $owner, name: $name) {
      pullRequest(number: $n) { number url title mergeable baseRefName closingIssuesReferences(first: 50) { nodes { number } } } } }' \
    --jq '.data.repository.pullRequest
      | "\(.number) \(.url) \(.mergeable) \(.baseRefName)\n\([.closingIssuesReferences.nodes[].number] | map(tostring) | join(" "))\n\(.title)"'
}

# "issue pr" lines: each open issue a PR closes or names in its title, for the comments.
TARGETS=""
for PR in "$@"; do
  INFO=$(pr_info "$PR")
  N=$(sed -n 1p <<< "$INFO" | cut -d' ' -f1)
  URL=$(sed -n 1p <<< "$INFO" | cut -d' ' -f2)
  STATE=$(sed -n 1p <<< "$INFO" | cut -d' ' -f3)
  BASE=$(sed -n 1p <<< "$INFO" | cut -d' ' -f4)
  case "$STATE" in
    MERGEABLE) CAN="mergeable into $BASE" ;;
    CONFLICTING)
      CAN="CONFLICTING with $BASE"
      echo "handoff.sh: warning: #$N conflicts with its base, $BASE. Rebase it and push, or it waits in" \
           "Handoff until someone notices." >&2 ;;
    *) CAN="mergeable state not known yet; check \`gh pr view $N --json mergeable\`" ;;
  esac
  CLOSES=$(sed -n 2p <<< "$INFO")
  NAMED=$(sed -n '3,$p' <<< "$INFO" | grep -oE '#[0-9]+' | tr -d '#' || true)
  gh api -X POST "repos/$REPO/issues/$N/labels" -f 'labels[]=handoff' > /dev/null
  sleep "$PAUSE"
  if [ $PROJECT_OK = yes ]; then
    if ITEM=$(project_gh item-add $NUMBER --owner $OWNER --url "$URL" --format json --jq .id 2> "$ERR") \
       && project_gh item-edit --id "$ITEM" --project-id "$PROJECT" --field-id "$FIELD" \
            --single-select-option-id "$OPTION" > /dev/null 2> "$ERR"; then
      sleep "$PAUSE"
    else
      label_only
    fi
  fi
  for I in $CLOSES; do TARGETS+="$I $N"$'\n'; done
  for I in $NAMED; do
    [ "$I" != "$N" ] || continue
    # A title may name a pull request, or a closed issue: the comment goes on open issues only.
    [ "$(gh api "repos/$REPO/issues/$I" --jq 'if .pull_request then "pr" else .state end' 2> /dev/null)" = open ] \
      && TARGETS+="$I $N"$'\n'
  done
  echo "handoff: $URL: $CAN$([ $PROJECT_OK = yes ] || echo ' (label only)')"
done

# One `**Handed off**` comment per issue, naming its PRs, in layer 1's form (schedule.py's claim_line).
if [ -n "$AGENT" ] && [[ "$AGENT" != */* ]]; then
  AGENT="$(gh api user --jq .login)/$AGENT"
fi
for I in $(cut -d' ' -f1 <<< "$TARGETS" | sort -un); do
  PRS=$(awk -v i="$I" '$1 == i { print $2 }' <<< "$TARGETS" | sort -un | tr '\n' ' ')
  # shellcheck disable=SC2086 # the PR numbers are words
  BODY=$(python3 - "$SCHEDULE_DIR" "$AGENT" $PRS <<'EOF'
import sys
sys.path.insert(0, sys.argv[1])
import schedule
agent = schedule.identity(sys.argv[2]) if sys.argv[2] else None
print(schedule.claim_line("handed off", agent, prs=[int(n) for n in sys.argv[3:]]))
EOF
)
  # Run again, it posts nothing new (a pipe into `grep -q` could fail by SIGPIPE under pipefail).
  SAID=$(gh api --paginate "repos/$REPO/issues/$I/comments" --jq '.[].body')
  if grep -qxF -- "$BODY" <<< "$SAID"; then
    echo "handoff: #$I already says $BODY"
    continue
  fi
  gh api -X POST "repos/$REPO/issues/$I/comments" -f body="$BODY" > /dev/null
  sleep "$PAUSE"
  echo "handoff: #$I: $BODY"
done
