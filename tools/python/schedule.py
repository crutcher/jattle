#!/usr/bin/env python3
"""The schedule order of Verne's open issues, kept in the GitHub project "Verne schedule".

  schedule.py list               the open issues in schedule order: rank, number, title, iteration
  schedule.py json               the same, as JSON
  schedule.py add N --kind K     adds issue N to the project, last in the order, of kind K
  schedule.py kind N K           sets issue N's kind: Feature, Meta or Introspection
  schedule.py next [--kind K]    the first open issue in the order that can start (its blockers
                                 closed; not an epic), of kind K if given
  schedule.py move N --after M   moves issue N to just after issue M (--first: to the top)
  schedule.py sync               renumbers Rank to follow the order dragged in the project, and
                                 derives each open issue's Iteration from that order
  --per-iteration N              (add, move, sync) open tasks per iteration; 8 by default
  schedule.py audit [--strict]   what keeps the schedule and the queue from showing the work
  schedule.py check              resolves the names this tool looks up (exit 1 if one is missing)
  schedule.py setup              creates the Agent field if it is missing; names the Status options
  schedule.py claim N --agent REF --branch B [--layers TEXT] [--session URL]
                                 claims issue N for a session: Status In progress, Agent REF, and a
                                 claim comment (the session URL, from --session or $CLAUDE_SESSION_URL)
  schedule.py review N           the claim's PR is up: Status In review
  schedule.py release N [--reason TEXT]
                                 gives a claim back: Agent cleared, Status Ready (Todo before it exists)
  schedule.py handoff [--add]    the Handoff and Float items, PRs by stack (base, mergeability, age):
                                 the triage input; --add adds their PRs that the project lacks
  schedule.py migrate-status [--apply] [--ready N]
                                 moves claims from the status:* labels onto Status, and marks the top
                                 qualifying items Ready (at most N, 15 by default); a dry run without --apply

The order is a rough plan of what comes next, separate from dependencies, which stay GitHub's
"blocked by" links. Its truth is the project's manual order, which the maintainer changes by
dragging items in the project's table. The Rank field (a number, lower first, spaced by 10) mirrors
it, so that other views and tools can sort by it. Dragging doesn't change Rank: `sync` brings it back
into step, changing as few ranks as it can. `list` and `json` read the dragged order, so they are
right even before a sync.

The Iteration field (two-week iterations) is derived from the order too, by `derive`: rescheduling is
dragging, and the iterations follow on the next sync. Tasks are walked in order, and each takes the
earliest iteration that has room (`--per-iteration`) and is later than those of its open blockers. An
epic (type Epic, or with no type, labelled `epic`) takes no room: it goes in the iteration of its
milestone's last open task, or, if its milestone has none, the first one after its blockers. A
blocker outside the project, or closed, is ignored; one later in the order can't push an issue back,
so the issue lands before its blocker and `sync` names it. When the issues need more iterations than the field has, `sync` adds them, two
weeks each, keeping the existing ones' ids. It writes an issue's iteration only when it changes.

The Kind field (a single select: Feature, Meta or Introspection) says which share of the
introspection:meta:feature budget an issue's work counts in (docs/META_CYCLE.md). The audits read it, and
`next --kind K` picks for a kind that is under its share.

The project is also the agents' work queue (docs/PLANNING.md): its Status field moves Backlog ->
Ready -> In progress -> In review -> Done, and the Agent field (text) holds the short ref of the
session that claimed an item. The Status options are looked up by name, case-insensitively (Todo
stands for Backlog). The maintainer added Ready and In review on 2026-12-24, and the queue moved onto
Status (`migrate-status`, #1327). Before that, the `status:in-progress` and `status:ready-for-review`
labels marked claims and `next` picked by the order; with both options, `claim`, `review` and
`release` remove those labels rather than add them, and `next` takes the first Ready item. Done is
never set on an open issue: the project's Auto-close issue workflow would close it.

Handoff and Float (FLOW.md) hold work by others outside the queue, each as a label and a Status
option that only a person sets: Handoff waits to be triaged into the queue at a plan step (`handoff`
lists it); Float is kept up to date but never merged. `next` never takes either; `claim` takes
another author's PR only in one of them.

The project, its fields and its items are looked up at run time by the project's title and owner.
"""
import argparse, datetime, json, os, re, subprocess, sys, time

OWNER = "crutcher"
REPO = "verne"
TITLE = "Verne schedule"
RANK, ITERATION, KIND, STATUS, AGENT = "Rank", "Iteration", "Kind", "Status", "Agent"
KINDS = ("Feature", "Meta", "Introspection")
# The work queue's states (docs/PLANNING.md), each with the Status option names that mean it, lower
# case, the preferred first: Todo is Backlog until the maintainer renames it.
QUEUE = {"backlog": ("backlog", "todo"), "ready": ("ready",), "progress": ("in progress",),
         "review": ("in review",), "done": ("done",), "handoff": ("handoff",), "float": ("float",)}
# The labels that marked claims before the Status options; kept in step until Ready and In review exist.
CLAIMED, IN_REVIEW = "status:in-progress", "status:ready-for-review"
# Work by others parked outside the queue (FLOW.md): Handoff is done work waiting to be triaged into
# the queue; Float is kept up to date but not merged. Each is a label and a Status option; only a
# person sets either. The label stays as the permission to touch another author's PR after triage.
HANDOFF, FLOAT, MERGEABLE = "handoff", "float", "mergeable"
# A Float PR whose head is older than this while main has moved is due a rebase.
FLOAT_STALE_DAYS = 7
LEASE_HOURS = 48
STEP = 10
PER_ITERATION = 8
# Seconds to wait after each write, under GitHub's secondary rate limit for mutations.
PAUSE = 1.0


def graphql(query, **variables):
    """Runs a GraphQL query or mutation through `gh`. Tests replace this function."""
    args = ["gh", "api", "graphql", "-f", f"query={query}"]
    for name, value in variables.items():
        args += ["-F" if isinstance(value, int) else "-f", f"{name}={value}"]
    out = subprocess.run(args, capture_output=True, text=True)
    if out.returncode:
        sys.exit(f"schedule.py: gh api graphql failed: {out.stderr.strip() or out.stdout.strip()}")
    if query.lstrip().startswith("mutation"):
        time.sleep(PAUSE)
    return json.loads(out.stdout)["data"]


ITERATIONS = "iterations { id title startDate duration } completedIterations { id title startDate duration }"


def iterations_of(config):
    """The Iteration field's configuration, as {"duration", "active", "completed"}: the iterations
    that are current or to come, which issues are placed in, and those that are over."""
    each = lambda its: [{"id": i["id"], "title": i["title"], "start": i["startDate"], "duration": i["duration"]}
                        for i in sorted(its or [], key=lambda i: i["startDate"])]
    return {"duration": config.get("duration") or 14, "active": each(config.get("iterations")),
            "completed": each(config.get("completedIterations"))}


def find_project():
    """The project titled `TITLE`, with its fields by name, or None."""
    data = graphql("""query($owner: String!, $title: String!) {
      user(login: $owner) { projectsV2(first: 20, query: $title) { nodes {
        id title fields(first: 50) { nodes { ... on ProjectV2FieldCommon { id name }
          ... on ProjectV2SingleSelectField { options { id name } }
          ... on ProjectV2IterationField { configuration { duration %s } } } } } } } }""" % ITERATIONS,
                   owner=OWNER, title=TITLE)
    found = [p for p in data["user"]["projectsV2"]["nodes"] if p["title"] == TITLE]
    if not found:
        return None
    return {"id": found[0]["id"], "fields": {f["name"]: f for f in found[0]["fields"]["nodes"] if f}}


def queue_state(name):
    """The queue state a Status option's name means ("backlog", "ready", "progress", "review" or
    "done"), case-insensitively; None for another name or none."""
    name = (name or "").strip().lower()
    return next((state for state, names in QUEUE.items() if name in names), None)


def queue_options(field):
    """The Status field's option ids by queue state, for the states it has an option for."""
    options = {}
    for o in (field or {}).get("options") or []:
        options.setdefault(o["name"].strip().lower(), o["id"])
    out = {}
    for state, names in QUEUE.items():
        for name in names:
            if name in options:
                out[state] = options[name]
                break
    return out


def project():
    """The project's id, the ids of its Rank, Iteration, Kind, Status and Agent fields, the Iteration
    field's iterations, the Kind field's options by name, and the Status field's by queue state."""
    found = find_project()
    if not found:
        sys.exit(f"schedule.py: no project titled {TITLE!r} for {OWNER}")
    fields = found["fields"]
    iteration = fields.get(ITERATION)
    kind = fields.get(KIND)
    status = fields.get(STATUS)
    agent = fields.get(AGENT)
    return {"id": found["id"], "rank": fields[RANK]["id"], "iteration": iteration and iteration["id"],
            "iterations": iterations_of((iteration or {}).get("configuration") or {}),
            "kind": kind and kind["id"], "kinds": {o["name"]: o["id"] for o in (kind or {}).get("options") or []},
            "status": status and status["id"], "statuses": queue_options(status), "agent": agent and agent["id"]}


def labels_mark_claims(proj):
    """Whether the `status:*` labels still mark claims: until Status has both Ready and In review."""
    return not ("ready" in proj["statuses"] and "review" in proj["statuses"])


def check():
    """The external names this tool looks up, resolved (spill 041: a rename changed `TITLE` while the
    project kept its old one): the repository, the project by its title, its Rank, Iteration, Kind,
    Status and Agent fields, the Kind field's options, and the Status options that exist today. Gives
    the names that don't resolve; raises `OSError` if GitHub can't be asked."""
    repo = subprocess.run(["gh", "repo", "view", f"{OWNER}/{REPO}", "--json", "name"], capture_output=True, text=True)
    if repo.returncode and ("Could not resolve" in repo.stderr or "not found" in repo.stderr.lower()):
        missing = [f"repository {OWNER}/{REPO}"]
    elif repo.returncode:
        raise OSError(repo.stderr.strip() or "gh repo view failed")
    else:
        missing = []
    found = find_project()
    if not found:
        return missing + [f"project {TITLE!r} of {OWNER}"]
    fields = found["fields"]
    missing += [f"field {name!r} of project {TITLE!r}" for name in (RANK, ITERATION, KIND, STATUS, AGENT)
                if name not in fields]
    if KIND in fields:
        options = {o["name"] for o in fields[KIND].get("options") or []}
        missing += [f"option {k!r} of field {KIND!r}" for k in KINDS if k not in options]
    if STATUS in fields:
        # Ready and In review are added later, in the web UI; these three are there today.
        have = queue_options(fields[STATUS])
        missing += [f"option {' or '.join(repr(n) for n in QUEUE[s])} of field {STATUS!r}"
                    for s in ("backlog", "progress", "done") if s not in have]
    return missing


def is_epic(issue_type, labels):
    """Whether an issue is an epic: its issue type is Epic, or, with no type set, it is labelled `epic`."""
    if issue_type and issue_type.get("name"):
        return issue_type["name"] == "Epic"
    return "epic" in labels


def items(proj):
    """Every issue in the project, in its manual (dragged) order, with what `derive` needs (its
    milestone, whether it is an epic, and the open issues of this repository that it is blocked by),
    and what the queue needs: its Status and queue state, Agent, labels, last update, and the pull
    requests that close it."""
    out, after = [], None
    while True:
        data = graphql("""query($id: ID!, $after: String) { node(id: $id) { ... on ProjectV2 {
          items(first: 100, after: $after, orderBy: {field: POSITION, direction: ASC}) {
            pageInfo { hasNextPage endCursor }
            nodes { id
              rank: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldNumberValue { number } }
              iteration: fieldValueByName(name: "%s") {
                ... on ProjectV2ItemFieldIterationValue { title iterationId startDate } }
              kind: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
              status: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
              agent: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldTextValue { text } }
              content { ... on Issue { id number title state url updatedAt issueType { name } milestone { title }
                labels(first: 50) { nodes { name } }
                closedByPullRequestsReferences(first: 10, includeClosedPrs: true) { nodes { number state updatedAt } }
                blockedBy(first: 100) { nodes { number state repository { nameWithOwner } } } } } } } } } }"""
                       % (RANK, ITERATION, KIND, STATUS, AGENT), id=proj["id"], **({"after": after} if after else {}))
        page = data["node"]["items"]
        for node in page["nodes"]:
            issue = node.get("content") or {}
            if "number" not in issue:
                continue  # a draft or a pull request
            rank = (node.get("rank") or {}).get("number")
            iteration = node.get("iteration") or {}
            labels = [l["name"] for l in (issue.get("labels") or {}).get("nodes", [])]
            status = (node.get("status") or {}).get("name")
            out.append({"item": node["id"], "issue": issue.get("id"), "number": issue["number"], "title": issue["title"],
                        "state": issue["state"], "url": issue["url"],
                        "rank": None if rank is None else int(rank) if rank == int(rank) else rank,
                        "iteration": iteration.get("title"), "iteration_id": iteration.get("iterationId"),
                        "iteration_start": iteration.get("startDate"),
                        "kind": (node.get("kind") or {}).get("name"),
                        "milestone": (issue.get("milestone") or {}).get("title"),
                        "type": (issue.get("issueType") or {}).get("name"),
                        "epic": is_epic(issue.get("issueType"), labels), "labels": labels,
                        "status": status, "queue": queue_state(status),
                        "agent": (node.get("agent") or {}).get("text") or None,
                        "updated": issue.get("updatedAt"),
                        "prs": [{"number": p["number"], "state": p["state"], "updated": p.get("updatedAt")}
                                for p in (issue.get("closedByPullRequestsReferences") or {}).get("nodes", [])],
                        "blockers": sorted(b["number"] for b in (issue.get("blockedBy") or {}).get("nodes", [])
                                           if b["state"] == "OPEN"
                                           and b["repository"]["nameWithOwner"] == f"{OWNER}/{REPO}")})
        if not page["pageInfo"]["hasNextPage"]:
            return out
        after = page["pageInfo"]["endCursor"]


def project_prs(proj):
    """Every pull request in the project, in its manual order, as rows like `items`' (with `pr` true,
    no blockers and no type) and their `author`, `base` and `head` branches, `mergeable` (GitHub's
    MERGEABLE, CONFLICTING or UNKNOWN), `created`, and `head_at`, when their head commit was made (a
    rebase renews it)."""
    out, after = [], None
    while True:
        data = graphql("""query($id: ID!, $after: String) { node(id: $id) { ... on ProjectV2 {
          items(first: 100, after: $after, orderBy: {field: POSITION, direction: ASC}) {
            pageInfo { hasNextPage endCursor }
            nodes { id
              status: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
              agent: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldTextValue { text } }
              content { ... on PullRequest { id number title state url createdAt updatedAt mergeable
                baseRefName headRefName author { login } labels(first: 30) { nodes { name } }
                commits(last: 1) { nodes { commit { committedDate } } } } } } } } } }""" % (STATUS, AGENT),
                       id=proj["id"], **({"after": after} if after else {}))
        page = data["node"]["items"]
        for node in page["nodes"]:
            pr = node.get("content") or {}
            if "baseRefName" not in pr:
                continue  # an issue or a draft
            status = (node.get("status") or {}).get("name")
            head = (pr.get("commits") or {}).get("nodes") or [{}]
            out.append(pr_row(pr, item=node["id"], status=status, agent=(node.get("agent") or {}).get("text") or None,
                              head_at=((head[-1] or {}).get("commit") or {}).get("committedDate")))
        if not page["pageInfo"]["hasNextPage"]:
            return out
        after = page["pageInfo"]["endCursor"]


def pr_row(pr, item=None, status=None, agent=None, head_at=None):
    """A pull request as a row, from GraphQL's fields or `gh pr list --json`'s (whose `id` is the node id)."""
    labels = [l["name"] for l in ((pr.get("labels") or {}).get("nodes", []) if isinstance(pr.get("labels"), dict)
                                  else pr.get("labels") or [])]
    return {"item": item, "issue": pr.get("id"), "number": pr["number"], "title": pr["title"], "state": pr["state"],
            "url": pr["url"], "pr": True, "status": status, "queue": queue_state(status), "agent": agent,
            "labels": labels, "author": (pr.get("author") or {}).get("login"), "base": pr.get("baseRefName"),
            "head": pr.get("headRefName"), "mergeable": pr.get("mergeable"), "created": pr.get("createdAt"),
            "updated": pr.get("updatedAt"), "head_at": head_at, "blockers": [], "type": None, "epic": False,
            "kind": None, "milestone": None, "rank": None, "prs": []}


def open_prs():
    """The repository's open pull requests, as `pr_row`s outside the project (no item or Status)."""
    out = subprocess.run(["gh", "pr", "list", "-R", f"{OWNER}/{REPO}", "--state", "open", "--limit", "1000", "--json",
                          "id,number,title,state,url,createdAt,updatedAt,mergeable,baseRefName,headRefName,author,labels"],
                         capture_output=True, text=True, check=True).stdout
    return [pr_row(p) for p in json.loads(out)]


def main_moved_at():
    """When main's head commit was made."""
    out = subprocess.run(["gh", "api", f"repos/{OWNER}/{REPO}/commits/main", "--jq", ".commit.committer.date"],
                         capture_output=True, text=True, check=True).stdout
    return out.strip() or None


def stacks_of(prs, wanted):
    """The stacks of pull requests that hold one of `wanted` (numbers), each as {"base", "main", "prs"}:
    the branch its bottom PR is based on, whether that is main, and its PRs bottom up. A PR sits on
    the open PR whose head branch is its base; `prs` are the open PRs, so a chain is followed through
    PRs outside `wanted` too. Stacks come in the order of their bottom PRs' numbers."""
    by_head = {p["head"]: p for p in prs if p.get("head")}

    def below(p):
        q = by_head.get(p.get("base"))
        return q if q is not None and q is not p else None

    def bottom(p):
        seen = {p["number"]}
        while (q := below(p)) is not None and q["number"] not in seen:
            seen.add(q["number"])
            p = q
        return p

    groups = {}
    for p in prs:
        groups.setdefault(bottom(p)["number"], []).append(p)
    out = []
    for root in sorted(groups):
        members = groups[root]
        if not any(p["number"] in wanted for p in members):
            continue
        depth = {}

        def level(p, seen=()):
            if p["number"] not in depth:
                q = below(p)
                depth[p["number"]] = 0 if q is None or q["number"] in seen else level(q, seen + (p["number"],)) + 1
            return depth[p["number"]]

        members.sort(key=lambda p: (level(p), p["number"]))
        base = members[0].get("base")
        out.append({"base": base, "main": base == "main", "prs": members})
    return out


def scheduled(proj):
    """The open issues in schedule order, each with its 1-based place in it."""
    rows = [r for r in items(proj) if r["state"] == "OPEN"]
    for place, row in enumerate(rows, 1):
        row["place"] = place
    return rows


def resequence(ranks):
    """New ranks for a list in its intended order, so that they rise along it.

    Keeps a longest rising run of the present ranks, and fills the others in between their kept
    neighbours (or by STEP after the last). Only where a gap is too narrow is the whole list
    renumbered by STEP. Returns {index: new rank} for the ranks that change.
    """
    n = len(ranks)
    # The longest strictly rising subsequence of the ranks that are set, by patience sorting.
    tails, back, prev = [], {}, {}
    for i, r in enumerate(ranks):
        if r is None:
            continue
        lo, hi = 0, len(tails)
        while lo < hi:
            mid = (lo + hi) // 2
            if ranks[tails[mid]] < r:
                lo = mid + 1
            else:
                hi = mid
        prev[i] = tails[lo - 1] if lo else None
        if lo == len(tails):
            tails.append(i)
        else:
            tails[lo] = i
    keep, i = set(), tails[-1] if tails else None
    while i is not None:
        keep.add(i)
        i = prev[i]
    new, i = {}, 0
    while i < n:
        if i in keep:
            i += 1
            continue
        j = i
        while j < n and j not in keep:
            j += 1
        low = ranks[i - 1] if i else 0
        if j == n:
            fill = [low + STEP * (k + 1) for k in range(j - i)]
        else:
            high = ranks[j]
            if high - low <= j - i:
                return {k: STEP * (k + 1) for k in range(n) if ranks[k] != STEP * (k + 1)}
            fill = [low + (high - low) * (k + 1) // (j - i + 1) for k in range(j - i)]
        for k, r in zip(range(i, j), fill):
            new[k] = r
        i = j
    return new


def set_rank(proj, item, rank):
    graphql("""mutation($p: ID!, $i: ID!, $f: ID!, $v: Float!) { updateProjectV2ItemFieldValue(input:
      {projectId: $p, itemId: $i, fieldId: $f, value: {number: $v}}) { clientMutationId } }""",
            p=proj["id"], i=item, f=proj["rank"], v=rank)


def set_kind(proj, item, kind):
    """Sets an item's Kind (one of `KINDS`)."""
    if not proj.get("kind"):
        sys.exit(f"schedule.py: the project has no {KIND!r} field (schedule.py check)")
    if kind not in proj["kinds"]:
        sys.exit(f"schedule.py: {kind!r} isn't an option of {KIND!r}: {', '.join(proj['kinds'])}")
    graphql("""mutation($p: ID!, $i: ID!, $f: ID!, $o: String!) { updateProjectV2ItemFieldValue(input:
      {projectId: $p, itemId: $i, fieldId: $f, value: {singleSelectOptionId: $o}}) { clientMutationId } }""",
            p=proj["id"], i=item, f=proj["kind"], o=proj["kinds"][kind])


def place_after(proj, item, after):
    graphql("""mutation($p: ID!, $i: ID!%s) { updateProjectV2ItemPosition(input:
      {projectId: $p, itemId: $i%s}) { clientMutationId } }""" % (
        (", $a: ID!", ", afterId: $a") if after else ("", "")),
            p=proj["id"], i=item, **({"a": after} if after else {}))


def sync_ranks(proj, rows, unset=()):
    """Makes the open issues' ranks rise along the dragged order; `unset` are issues whose rank to
    disregard (one just moved). Returns the ranks it changed, as {number: rank}."""
    changed = {}
    for k, rank in resequence([None if r["number"] in unset else r["rank"] for r in rows]).items():
        if rows[k]["rank"] != rank:
            set_rank(proj, rows[k]["item"], rank)
            rows[k]["rank"] = changed[rows[k]["number"]] = rank
    return changed


def derive(rows, per=PER_ITERATION):
    """Each open issue's iteration, from the schedule order: {number: index}, 0 for the current
    iteration. An index can pass the field's last iteration; `sync` adds iterations for it.

    `rows` are the open issues in schedule order, each with its `number`, `milestone`, `epic` and
    `blockers`. Tasks are walked in order: each takes the earliest iteration with fewer than `per`
    tasks that is later than those of its blockers placed so far. A blocker outside `rows` is ignored,
    and so is one not placed yet (later in the order), so an issue can land before its blocker
    (`conflicts` lists those). An epic takes no room: it goes in the iteration of its milestone's last
    task, or a blocker's outside the milestone if that is later, or, with no task there, the first one
    after its blockers. An epic's tasks are the issues of
    its milestone that aren't epics, as in `dashboard_data.py`'s progress of an epic.
    """
    inside = {r["number"]: r for r in rows}
    tasks = {}
    for r in rows:
        if not r["epic"] and r["milestone"]:
            tasks.setdefault(r["milestone"], []).append(r["number"])
    place, load = {}, {}

    def epic_place(r, seen):
        mine = tasks.get(r["milestone"]) if r["milestone"] else None
        if mine:
            placed = [place[t] for t in mine if t in place]
            if not placed:
                return None
            # A blocker outside the milestone holds the epic back to its own iteration (#1341):
            # an epic may share its blocker's iteration, as `conflicts` allows.
            at = max(placed)
            for b in r["blockers"]:
                if b not in inside or b in seen or b in mine:
                    continue
                bp = epic_place(inside[b], seen | {b}) if inside[b]["epic"] else place.get(b)
                if bp is not None:
                    at = max(at, bp)
            return at
        return after(r, seen)

    def after(r, seen):
        """The first iteration later than those of `r`'s blockers that are known."""
        low = 0
        for b in r["blockers"]:
            if b not in inside or b in seen:
                continue
            at = epic_place(inside[b], seen | {b}) if inside[b]["epic"] else place.get(b)
            if at is not None:
                low = max(low, at + 1)
        return low

    for r in rows:
        if r["epic"]:
            continue
        at = after(r, {r["number"]})
        while load.get(at, 0) >= per:
            at += 1
        place[r["number"]] = at
        load[at] = load.get(at, 0) + 1
    for r in rows:
        if r["epic"]:
            place[r["number"]] = epic_place(r, {r["number"]}) or 0
    return place


def conflicts(rows, place):
    """The (issue, blocker) pairs where an issue is placed before its blocker: in an earlier
    iteration, or for a task, in the same one. (An epic shares its last task's iteration.)"""
    inside = {r["number"]: r for r in rows}
    return [(r["number"], b) for r in rows for b in r["blockers"] if b in inside
            and (place[r["number"]] < place[b] or (place[r["number"]] == place[b] and not r["epic"]))]


def next_iterations(its, count):
    """`count` iterations after those in `its` (the field's iterations, all of them, by start),
    continuing their titles' numbering and dates."""
    last = its[-1]
    start = datetime.date.fromisoformat(last["start"])
    duration = last["duration"]
    m = re.fullmatch(r"(.*?)(\d+)", last["title"])
    prefix, number = (m.group(1), int(m.group(2))) if m else ("Iteration ", len(its))
    out = []
    for k in range(1, count + 1):
        start += datetime.timedelta(days=duration)
        out.append({"title": f"{prefix}{number + k}", "start": start.isoformat(), "duration": duration})
    return out


def add_iterations(proj, count):
    """Adds `count` iterations to the end of the Iteration field. The update replaces the field's
    whole configuration, so it sends every existing iteration with its id, which keeps the issues
    placed in it. Returns False, and changes nothing, if GitHub refuses."""
    its = proj["iterations"]
    every = sorted(its["completed"] + its["active"], key=lambda i: i["start"])
    new = next_iterations(every, count)
    literal = lambda i: "{%s}" % ", ".join(
        ([f"id: {json.dumps(i['id'])}"] if "id" in i else [])
        + [f"title: {json.dumps(i['title'])}", f"startDate: {json.dumps(i['start'])}", f"duration: {i['duration']}"])
    try:
        data = graphql("""mutation($f: ID!) { updateProjectV2Field(input: {fieldId: $f, iterationConfiguration: {
          startDate: %s, duration: %d, iterations: [%s]}}) { projectV2Field {
            ... on ProjectV2IterationField { configuration { duration %s } } } } }""" % (
            json.dumps(every[0]["start"]), its["duration"], ", ".join(literal(i) for i in every + new), ITERATIONS),
                       f=proj["iteration"])
    except SystemExit as e:
        print(f"schedule.py: couldn't add iterations: {e}", file=sys.stderr)
        return False
    proj["iterations"] = iterations_of(data["updateProjectV2Field"]["projectV2Field"]["configuration"])
    kept = {i["id"] for i in proj["iterations"]["active"] + proj["iterations"]["completed"]}
    lost = [i["title"] for i in every if i["id"] not in kept]
    if lost:
        print(f"schedule.py: GitHub gave new ids to {', '.join(lost)}; their issues lost them", file=sys.stderr)
    return True


def set_iteration(proj, item, iteration):
    graphql("""mutation($p: ID!, $i: ID!, $f: ID!, $v: String!) { updateProjectV2ItemFieldValue(input:
      {projectId: $p, itemId: $i, fieldId: $f, value: {iterationId: $v}}) { clientMutationId } }""",
            p=proj["id"], i=item, f=proj["iteration"], v=iteration)


def sync_iterations(proj, rows, per=PER_ITERATION):
    """Sets each open issue's Iteration to the one `derive` gives, adding iterations to the field if
    it needs more, or putting the overflow in the last one if GitHub won't add them. Writes only the
    issues whose iteration changes. Returns ({number: title} changed, the conflicts, the overflow)."""
    if not proj["iteration"]:
        sys.exit(f"schedule.py: the project has no {ITERATION!r} field")
    place = derive(rows, per)
    needed = max(place.values(), default=-1) + 1
    overflow = []
    if needed > len(proj["iterations"]["active"]):
        if not proj["iterations"]["active"] or not add_iterations(proj, needed - len(proj["iterations"]["active"])):
            last = len(proj["iterations"]["active"]) - 1
            if last < 0:
                sys.exit(f"schedule.py: the {ITERATION!r} field has no current or future iteration")
            overflow = sorted(n for n, at in place.items() if at > last)
            place = {n: min(at, last) for n, at in place.items()}
    active = proj["iterations"]["active"]
    changed = {}
    for r in rows:
        it = active[place[r["number"]]]
        if r["iteration_id"] != it["id"]:
            set_iteration(proj, r["item"], it["id"])
            r.update(iteration=it["title"], iteration_id=it["id"], iteration_start=it["start"])
            changed[r["number"]] = it["title"]
    return changed, conflicts(rows, place), overflow


def sync(proj, unset=(), per=PER_ITERATION):
    """Brings Rank into step with the dragged order (`sync_ranks`), then derives the iterations from
    it (`sync_iterations`). Returns the ranks changed, as {number: rank}, then what
    `sync_iterations` returns."""
    rows = scheduled(proj)
    return (sync_ranks(proj, rows, unset), *sync_iterations(proj, rows, per))


def find(rows, number):
    for row in rows:
        if row["number"] == number:
            return row
    sys.exit(f"schedule.py: #{number} isn't in the project (schedule.py add {number})")


def add(proj, number, per=PER_ITERATION, kind=None):
    rows = items(proj)
    if any(r["number"] == number for r in rows):
        print(f"#{number} is already in the project")
        if kind:
            set_kind(proj, find(rows, number)["item"], kind)
        return None
    issue = graphql("""query($o: String!, $r: String!, $n: Int!) { repository(owner: $o, name: $r) {
      issue(number: $n) { id } } }""", o=OWNER, r=REPO, n=number)["repository"]["issue"]
    item = graphql("""mutation($p: ID!, $c: ID!) { addProjectV2ItemById(input: {projectId: $p, contentId: $c})
      { item { id } } }""", p=proj["id"], c=issue["id"])["addProjectV2ItemById"]["item"]["id"]
    if rows:
        place_after(proj, item, rows[-1]["item"])
    if kind:
        set_kind(proj, item, kind)
    return sync(proj, unset={number}, per=per)


def claim_state(row):
    """"review", "progress" or None: whether an issue is claimed, by its Status or by the older labels
    (which a migrated issue no longer carries). `row` has `labels`, and `queue` if it is in the project."""
    labels = row.get("labels") or ()
    if row.get("queue") == "review" or IN_REVIEW in labels:
        return "review"
    if row.get("queue") == "progress" or CLAIMED in labels:
        return "progress"
    return None


# Issue types that are never queue work (docs/PLANNING.md): reports against Julia or Rattle, kept in
# their own view, and standing logs. With no type set, the upstream labels say the same.
NOT_WORK_TYPES = ("Upstream report", "Log")
UPSTREAM_LABELS = ("upstream-julia", "upstream-rattle")


def not_work(row):
    """Whether an issue is never taken from the queue: type Upstream report or Log, or, with no type,
    an upstream label."""
    if row.get("type"):
        return row["type"] in NOT_WORK_TYPES
    return any(l in UPSTREAM_LABELS for l in row.get("labels") or ())


def parked(row):
    """"handoff", "float" or None: whether an item waits outside the queue. Its Status says so; or,
    with no Status at all (before the project gave it one), its `handoff` label (which wins) or
    `float` label. The labels are a lasting permission and Status the queue state, so a labelled item
    that triage put in Backlog (or anywhere else) stays there."""
    queue, labels = row.get("queue"), row.get("labels") or ()
    if queue in ("handoff", "float"):
        return queue
    if queue is None:
        if HANDOFF in labels:
            return "handoff"
        if FLOAT in labels:
            return "float"
    return None


def floating(row):
    """Whether an item is in Float: its Status, or its `float` label without `handoff` (the label
    outlasts a claim, whose Status is In Progress)."""
    labels = row.get("labels") or ()
    return row.get("queue") == "float" or (FLOAT in labels and HANDOFF not in labels and row.get("queue") != "handoff")


def next_item(rows, kind=None, ready=False):
    """The first open issue in schedule order that can start, of `kind` if given (META_CYCLE's Pick:
    a kind under its share takes its first item); or None. One that can start has its blockers closed,
    isn't an epic, isn't claimed, is work (`not_work`), and isn't in Handoff or Float (`parked`,
    `floating`). With `ready` (once the Status field has a
    Ready option), it must also be Ready and carry no `decision`."""
    for r in rows:
        if r["state"] != "OPEN" or r["epic"] or r["blockers"] or (kind is not None and r.get("kind") != kind):
            continue
        if claim_state(r) or not_work(r) or parked(r) or floating(r):
            continue
        if ready and (r.get("queue") != "ready" or "decision" in (r.get("labels") or ())):
            continue
        return r
    return None


# ---- The work queue: claims (docs/PLANNING.md, "The work queue")

def set_status(proj, item, state, closed=False):
    """Sets an item's Status to the option for queue state `state`. Done only with `closed`, for an
    issue that is already closed: the project's *Auto-close issue* workflow closes an open issue set
    to Done (the maintainer, 2026-12-24), and its *Item closed* workflow sets Done on its own."""
    if state == "done" and not closed:
        sys.exit("schedule.py: Done is set only on a closed issue (Auto-close issue would close an open one)")
    if not proj.get("status") or state not in proj["statuses"]:
        sys.exit(f"schedule.py: the project's {STATUS!r} field has no option for {' or '.join(QUEUE[state])}")
    graphql("""mutation($p: ID!, $i: ID!, $f: ID!, $o: String!) { updateProjectV2ItemFieldValue(input:
      {projectId: $p, itemId: $i, fieldId: $f, value: {singleSelectOptionId: $o}}) { clientMutationId } }""",
            p=proj["id"], i=item, f=proj["status"], o=proj["statuses"][state])


def set_agent(proj, item, agent):
    """Sets an item's Agent field to `agent`, or clears it if `agent` is empty."""
    if not proj.get("agent"):
        sys.exit(f"schedule.py: the project has no {AGENT!r} field (schedule.py setup creates it)")
    if agent:
        graphql("""mutation($p: ID!, $i: ID!, $f: ID!, $v: String!) { updateProjectV2ItemFieldValue(input:
          {projectId: $p, itemId: $i, fieldId: $f, value: {text: $v}}) { clientMutationId } }""",
                p=proj["id"], i=item, f=proj["agent"], v=agent)
    else:
        graphql("""mutation($p: ID!, $i: ID!, $f: ID!) { clearProjectV2ItemFieldValue(input:
          {projectId: $p, itemId: $i, fieldId: $f}) { clientMutationId } }""", p=proj["id"], i=item, f=proj["agent"])


LABEL_IDS = {}


def label_id(name):
    if name in LABEL_IDS:
        return LABEL_IDS[name]
    found = graphql("""query($o: String!, $r: String!, $l: String!) { repository(owner: $o, name: $r) {
      label(name: $l) { id } } }""", o=OWNER, r=REPO, l=name)["repository"]["label"]
    if not found:
        sys.exit(f"schedule.py: {OWNER}/{REPO} has no label {name!r}")
    LABEL_IDS[name] = found["id"]
    return found["id"]


def relabel(row, add=(), remove=()):
    """Adds the labels in `add` that `row`'s issue lacks, and removes those in `remove` it has."""
    labels = row.get("labels") or []
    for names, verb in (([n for n in add if n not in labels], "add"), ([n for n in remove if n in labels], "remove")):
        if not names:
            continue
        mutation = "addLabelsToLabelable" if verb == "add" else "removeLabelsFromLabelable"
        # `graphql` passes strings only, so the label ids go into the text.
        graphql("""mutation($s: ID!) { %s(input: {labelableId: $s, labelIds: %s}) { clientMutationId } }"""
                % (mutation, json.dumps([label_id(n) for n in names])), s=row["issue"])
        row["labels"] = [l for l in labels if l not in names] if verb == "remove" else labels + names
        labels = row["labels"]


def comment(row, body):
    graphql("""mutation($s: ID!, $b: String!) { addComment(input: {subjectId: $s, body: $b}) { clientMutationId } }""",
            s=row["issue"], b=body)


def open_row(proj, number):
    """The open issue or pull request `number` in the project."""
    rows = items(proj)
    if not any(r["number"] == number for r in rows):
        rows = project_prs(proj) or rows
    row = find(rows, number)
    if row["state"] != "OPEN":
        sys.exit(f"schedule.py: #{number} is closed")
    return row


def claim(proj, number, agent, branch, layers=None, session=None, force=False):
    """Claims issue `number` for the session whose short ref is `agent`: Status In progress, Agent
    `agent`, the `status:in-progress` label while labels mark claims (once they don't, any claim label
    is removed), and a claim comment naming the
    session URL, the branch and the planned layers. Refuses an issue another session holds unless
    `force`. Warns (on stderr) if it isn't Ready, is blocked, or carries a `decision`. Returns the
    comment."""
    session = session or os.environ.get("CLAUDE_SESSION_URL")
    if not session:
        sys.exit("schedule.py claim: give the session URL (--session URL, or $CLAUDE_SESSION_URL)")
    if not proj.get("agent"):
        sys.exit(f"schedule.py: the project has no {AGENT!r} field (schedule.py setup creates it)")
    if "progress" not in proj["statuses"]:
        sys.exit(f"schedule.py: the project's {STATUS!r} field has no 'In progress' option")
    row = open_row(proj, number)
    labels = row["labels"]
    handed = row.get("queue") == "handoff" or HANDOFF in labels
    if row.get("pr") and row.get("author") != OWNER and not (handed or floating(row)):
        sys.exit(f"schedule.py claim: #{number} is {row.get('author')}'s pull request: an agent takes another "
                 "author's PR only in Handoff or Float (FLOW.md)")
    if floating(row) and not handed:
        print(f"schedule.py claim: #{number} is in Float: keep it up to date (rebase, push), but never merge it, "
              f"close it or add `{MERGEABLE}` (FLOW.md)", file=sys.stderr)
    holder = row["agent"] or ("another session" if claim_state(row) else None)
    if claim_state(row) and holder != agent and not force:
        sys.exit(f"schedule.py claim: #{number} is claimed by {holder} ({row['status'] or CLAIMED}); "
                 "--force to take it over")
    if "ready" in proj["statuses"] and row["queue"] not in ("ready", "progress") and not (handed or floating(row)):
        print(f"schedule.py claim: #{number} isn't Ready (it is {row['status'] or 'without a Status'})", file=sys.stderr)
    if row["blockers"]:
        print(f"schedule.py claim: #{number} is blocked by {' '.join(f'#{b}' for b in row['blockers'])}",
              file=sys.stderr)
    if "decision" in row["labels"]:
        print(f"schedule.py claim: #{number} has an open `decision`", file=sys.stderr)
    set_status(proj, row["item"], "progress")
    set_agent(proj, row["item"], agent)
    if labels_mark_claims(proj):
        relabel(row, add=[CLAIMED], remove=[IN_REVIEW])
    else:
        relabel(row, remove=[CLAIMED, IN_REVIEW])
    body = "\n".join([f"**Claimed** by agent `{agent}`: {session}", f"- Branch: `{branch}`"]
                     + ([f"- Layers: {layers}"] if layers else [])
                     + (["- Float: kept up to date, not merged (FLOW.md)"] if floating(row) and not handed else [])
                     + [f"\nA claim with no commit or PR activity for {LEASE_HOURS} hours goes back to the queue "
                        "(docs/PLANNING.md)."])
    comment(row, body)
    return body


def review(proj, number):
    """Marks a claimed issue's PR as up: Status In review once that option exists, and while labels
    mark claims, `status:ready-for-review` in place of `status:in-progress` (once they don't, both
    are removed)."""
    row = open_row(proj, number)
    if "review" in proj["statuses"]:
        set_status(proj, row["item"], "review")
    if labels_mark_claims(proj):
        relabel(row, add=[IN_REVIEW], remove=[CLAIMED])
    else:
        relabel(row, remove=[CLAIMED, IN_REVIEW])


def release(proj, number, reason=None):
    """Gives a claim back to the queue: Agent cleared, Status Ready (Backlog, today's Todo, before
    Ready exists; Float for an item in Float, so that it doesn't become Ready to merge), the claim
    labels removed, and a comment saying so (with `reason` if given)."""
    row = open_row(proj, number)
    back = "ready" if "ready" in proj["statuses"] else "backlog"
    if floating(row) and "float" in proj["statuses"]:
        back = "float"
    set_status(proj, row["item"], back)
    if proj.get("agent") and row["agent"]:
        set_agent(proj, row["item"], None)
    relabel(row, remove=[CLAIMED, IN_REVIEW])
    was = f" by agent `{row['agent']}`" if row["agent"] else ""
    comment(row, f"**Released**: the claim{was} is given back to the queue." + (f" {reason}" if reason else ""))


def setup(found=None):
    """Creates the Agent field if the project lacks it; returns lines saying what it did and which
    queue states the Status field has an option for (Ready and In review are added in the web UI)."""
    found = found or find_project()
    if not found:
        sys.exit(f"schedule.py: no project titled {TITLE!r} for {OWNER}")
    lines = []
    if AGENT in found["fields"]:
        lines.append(f"field {AGENT!r}: present")
    else:
        graphql("""mutation($p: ID!, $n: String!) { createProjectV2Field(input: {projectId: $p, dataType: TEXT,
          name: $n}) { projectV2Field { ... on ProjectV2Field { id name } } } }""", p=found["id"], n=AGENT)
        lines.append(f"field {AGENT!r}: created")
    have = queue_options(found["fields"].get(STATUS))
    names = {o["id"]: o["name"] for o in (found["fields"].get(STATUS) or {}).get("options") or []}
    for state, wanted in QUEUE.items():
        lines.append(f"{STATUS} for {state}: " + (repr(names[have[state]]) if state in have
                                                  else f"missing; add {wanted[0].capitalize()!r} in the web UI"))
    return lines


# ---- Moving the queue from the `status:*` labels onto Status (#1327; docs/PLANNING.md)

# The session ref in a claim comment's first line: "agent `a469d9`" (schedule.py's own) or "session
# a469d9" (the hand-written ones). A ref is 6 to 12 lower-case hex digits; "session_01..." in a URL isn't.
CLAIM_REF = re.compile(r"\b(?:agent|session)\s+`?([0-9a-f]{6,12})`?(?![0-9A-Za-z_])")
# Issue types a Ready item can have: the rest (Epic, RFC, Upstream report, Log) are never queue work.
READY_TYPES = ("Task", "Bug", "Enhancement")
# How many items `migrate-status` leaves Ready at most: the top of the order, conservatively.
READY_LIMIT = 15
# A plan on the issue (its body or a comment): a plan, layers, steps, scope or acceptance heading, a
# "Layer N" line, or a task list.
PLAN = re.compile(r"(?im)^\s*#{1,6}[^\n]*\b(?:plan|layers?|steps|scope|acceptance)\b"
                  r"|^\s*(?:[-*]\s*|\d+\.\s*)?\**(?:layer|L)\s*\d+\b|^\s*[-*]\s*\[[ xX]\]")
# A design document named: a page under docs/design/, or an RFC.
DESIGN_DOC = re.compile(r"docs/design/[\w.-]+\.md|\bRFC\s*\d+")


def claim_ref(comments):
    """The session ref of the latest claim comment (one starting "**Claimed"), or None if there is none,
    a "**Released" comment follows it, or it names no ref. `comments` are bodies, oldest first."""
    for body in reversed(comments):
        text = body.lstrip()
        if text.startswith("**Released"):
            return None
        if text.startswith("**Claimed"):
            found = CLAIM_REF.search(text.splitlines()[0])
            return found.group(1) if found else None
    return None


def has_plan(row, detail):
    """Whether an issue meets the Ready bar's planning part as far as its text shows: layer
    sub-issues, a plan or layer list in its body or a comment, or, for Kind Feature, a design
    document named."""
    texts = [detail.get("body") or ""] + list(detail.get("comments") or [])
    if detail.get("subs") or any(PLAN.search(t) for t in texts):
        return True
    return row.get("kind") == "Feature" and any(DESIGN_DOC.search(t) for t in texts)


def is_layer(detail):
    """Whether an issue is a layer: a sub-issue of an open issue that isn't an epic. (A sub-issue of an
    epic is a task.)"""
    parent = detail.get("parent")
    if not parent or parent.get("state") != "OPEN":
        return False
    return not is_epic({"name": parent["type"]} if parent.get("type") else None, parent.get("labels") or [])


def plan_migration(rows, labelled, details, limit=READY_LIMIT, options=()):
    """What `migrate-status` changes, without changing it.

    `rows` are the project's issues in schedule order (`items`); `labelled` the repository's issues
    with a `status:*` label, each with its `number`, `issue` (node id), `state` and `labels`;
    `details` the open issues' text by number (`issue_details`). Returns:
      changes         [{number, item, issue, status, agent, remove}]: the Status to set (a queue state,
                      or None to leave it), the Agent to set (or None), the labels to remove. An issue
                      outside the project has no item and only loses its labels;
      no_agent        open issues labelled in progress whose claim comment names no session ref;
      comment_claims  open issues claimed by a comment only (no label, no Status), left out of Ready;
      ready           the issues it makes Ready (with those already Ready, at most `limit`);
      outside         open labelled issues the project doesn't hold (`add` them; left alone).
    The labelled states map: `status:ready-for-review` is In review, `status:in-progress` In progress
    (Agent from the latest claim comment, when it names one); a closed issue is Done; an open issue
    with no Status is Backlog; one labelled `handoff` or `float` with no Status (`parked`; a Backlog one stays)
    goes to Handoff or Float, if `options` (the queue states Status has options for) holds it. Ready is for open Backlog issues of a type in `READY_TYPES`, in order:
    unblocked, no `decision`, not claimed, not a layer (`is_layer`), with Kind, a milestone and a Rank
    set, and a plan (`has_plan`)."""
    changes, no_agent, comment_claims, ready, outside = [], [], [], [], []
    in_project = {r["number"] for r in rows}
    have_ready = sum(1 for r in rows if r["state"] == "OPEN" and r.get("queue") == "ready")
    for r in rows:
        labels = r.get("labels") or []
        remove = [l for l in (CLAIMED, IN_REVIEW) if l in labels]
        detail = details.get(r["number"]) or {}
        status, agent = None, None
        if r["state"] != "OPEN":
            status = "done" if r.get("queue") != "done" else None
        elif IN_REVIEW in labels:
            status = "review" if r.get("queue") != "review" else None
        elif CLAIMED in labels:
            status = "progress" if r.get("queue") != "progress" else None
            if not r.get("agent"):
                agent = claim_ref(detail.get("comments") or [])
                if not agent:
                    no_agent.append(r["number"])
        elif parked(r) and parked(r) != r.get("queue"):
            if parked(r) in options:
                status = parked(r)
            elif r.get("queue") is None:
                status = "backlog"
        else:
            if r.get("queue") is None:
                status = "backlog"
            if (r.get("queue") in (None, "backlog") and not r.get("agent") and not parked(r) and not floating(r)
                    and HANDOFF not in labels):
                if claim_ref(detail.get("comments") or []):
                    comment_claims.append(r["number"])
                elif (have_ready + len(ready) < limit and r.get("type") in READY_TYPES and not r["blockers"]
                      and "decision" not in labels and not is_layer(detail) and r.get("kind") and r.get("milestone")
                      and r.get("rank") is not None and has_plan(r, detail)):
                    status = "ready"
                    ready.append(r["number"])
        if status or agent or remove:
            changes.append({"number": r["number"], "item": r["item"], "issue": r.get("issue"), "status": status,
                            "agent": agent, "remove": remove})
    for i in labelled:
        if i["number"] in in_project:
            continue
        if i["state"] == "OPEN":
            outside.append(i["number"])
            continue
        remove = [l for l in (CLAIMED, IN_REVIEW) if l in i["labels"]]
        if remove:
            changes.append({"number": i["number"], "item": None, "issue": i["issue"], "status": None, "agent": None,
                            "remove": remove})
    return {"changes": changes, "no_agent": no_agent, "comment_claims": comment_claims, "ready": ready,
            "outside": sorted(outside)}


STATE_NAMES = {"backlog": "Backlog", "ready": "Ready", "progress": "In Progress", "review": "In Review", "done": "Done",
               "handoff": "Handoff", "float": "Float"}


def describe(change, rows_by_number):
    """One line saying what a migration change does."""
    row = rows_by_number.get(change["number"]) or {}
    parts = []
    if change["status"]:
        parts.append(f"Status {row.get('status') or '(none)'} -> {STATE_NAMES[change['status']]}")
    if change["agent"]:
        parts.append(f"Agent {change['agent']}")
    if change["remove"]:
        parts.append("remove " + ", ".join(change["remove"]))
    if not change["item"]:
        parts.append("(not in the project)")
    return f"#{change['number']}: " + "; ".join(parts)


def issue_details(numbers, batch=20):
    """Each issue's body, layer sub-issue count, parent (number, state, type, labels) and last 50
    comments' bodies, by number, for `plan_migration`."""
    out = {}
    numbers = sorted(set(numbers))
    for k in range(0, len(numbers), batch):
        part = numbers[k:k + batch]
        fields = " ".join(f"""i{n}: issue(number: {n}) {{ number body subIssues(first: 1) {{ totalCount }}
          parent {{ number state issueType {{ name }} labels(first: 20) {{ nodes {{ name }} }} }}
          comments(last: 50) {{ nodes {{ body }} }} }}""" for n in part)
        data = graphql("query($o: String!, $r: String!) { repository(owner: $o, name: $r) { %s } }" % fields,
                       o=OWNER, r=REPO)["repository"]
        for n in part:
            i = data.get(f"i{n}") or {}
            parent = i.get("parent")
            out[n] = {"body": i.get("body") or "", "subs": (i.get("subIssues") or {}).get("totalCount", 0),
                      "parent": parent and {"number": parent["number"], "state": parent["state"],
                                            "type": (parent.get("issueType") or {}).get("name"),
                                            "labels": [l["name"] for l in (parent.get("labels") or {}).get("nodes", [])]},
                      "comments": [c["body"] for c in (i.get("comments") or {}).get("nodes", [])]}
    return out


def labelled_issues():
    """The repository's issues, open or closed, with a `status:*` claim label."""
    out = {}
    for label in (CLAIMED, IN_REVIEW):
        got = subprocess.run(["gh", "issue", "list", "-R", f"{OWNER}/{REPO}", "--label", label, "--state", "all",
                              "--limit", "1000", "--json", "id,number,state,labels"],
                             capture_output=True, text=True, check=True).stdout
        for i in json.loads(got):
            out[i["number"]] = {"number": i["number"], "issue": i["id"], "state": i["state"],
                                "labels": [l["name"] for l in i["labels"]]}
    return [out[n] for n in sorted(out)]


def migrate_status(proj, rows, plan, apply=False):
    """Prints `plan`'s changes and, with `apply`, makes them (one write a second). Returns the lines."""
    by_number = {r["number"]: r for r in rows}
    lines = [describe(c, by_number) for c in plan["changes"]]
    for line in lines:
        print(line)
    if not apply:
        return lines
    for c in plan["changes"]:
        if c["status"]:
            closed = (by_number.get(c["number"]) or {}).get("state") not in (None, "OPEN")
            set_status(proj, c["item"], c["status"], closed=closed)
        if c["agent"]:
            set_agent(proj, c["item"], c["agent"])
        if c["remove"]:
            relabel({"issue": c["issue"], "labels": list(c["remove"])}, remove=c["remove"])
    return lines


def move(proj, number, after, per=PER_ITERATION):
    rows = items(proj)
    row = find(rows, number)
    place_after(proj, row["item"], find(rows, after)["item"] if after else None)
    return sync(proj, unset={number}, per=per)


def show(rows):
    for r in rows:
        rank = "-" if r["rank"] is None else r["rank"]
        kind = f"  ({r['kind']})" if r.get("kind") else ""
        held = f"  <{r.get('status') or CLAIMED}: {r['agent']}>" if r.get("agent") else ""
        print(f"{rank:>6}  #{r['number']:<5} {r['title']}" + (f"  [{r['iteration']}]" if r["iteration"] else "")
              + kind + held)


def report(proj, result, verbose):
    """Prints the issues placed before a blocker and the overflow; if `verbose`, also what a sync
    changed and how many open issues each iteration holds."""
    ranks, iterations, clashes, overflow = result
    if verbose:
        for number, rank in ranks.items():
            print(f"#{number}: rank {rank}")
        for number, title in iterations.items():
            print(f"#{number}: {title}")
    for number, blocker in clashes:
        print(f"#{number} is placed before its blocker #{blocker}, which is later in the order")
    if overflow:
        print(f"no room in the field for {' '.join(f'#{n}' for n in overflow)}: put in the last iteration")
    if not verbose:
        return
    counts = {}
    for r in scheduled(proj):
        counts[r["iteration"]] = counts.get(r["iteration"], 0) + 1
    for it in proj["iterations"]["active"]:
        print(f"{it['title']} ({it['start']}): {counts.get(it['title'], 0)} open issues")


def parked_work(issues, prs, every_open_pr):
    """The work waiting outside the queue, for `handoff` and the console: {"issues", "prs", "stacks"}.
    `issues` and `prs` are the project's (`items`, `project_prs`); `every_open_pr` the repository's
    open PRs (`open_prs`). Each open issue or PR in Handoff or Float (`parked`, or `floating`) is
    listed, with `parked` set to "handoff" or "float"; a PR the project doesn't hold has no `item`.
    `stacks` are the stacks those PRs are in (`stacks_of`), every PR of them with its `parked`."""
    in_project = {p["number"]: p for p in prs}
    merged = []
    for p in every_open_pr:
        q = dict(in_project.get(p["number"]) or p)
        for k in ("base", "head", "mergeable", "created", "author"):
            q[k] = q.get(k) or p.get(k)
        merged.append(q)

    def mark(r):
        r["parked"] = parked(r) or ("float" if floating(r) else None)
        return r

    merged = [mark(p) for p in merged]
    waiting = [p for p in merged if p["parked"]]
    return {"issues": [r for r in map(lambda r: mark(dict(r)), issues) if r["state"] == "OPEN" and r["parked"]],
            "prs": waiting, "stacks": stacks_of(merged, {p["number"] for p in waiting})}


def audit(rows, repo_open, now, stale_hours=LEASE_HOURS, prs=(), main_at=None):
    """What keeps the schedule and the queue from showing the work: a read-only check, for a plan step.

    `rows` are the project's issues in schedule order (`items`; `scheduled` gives only the open ones,
    and then the closed issues' checks find nothing); `repo_open` the repository's open issues, each
    with its `number`, `labels` (names) and `updatedAt` (ISO 8601); `now` a datetime. Gives lists of
    issue numbers, and pairs for `conflicts`:
      missing          open issues of the repository that the project doesn't hold (`add` them);
      no_kind          open project issues with no Kind;
      no_task          epics whose milestone has no open task in the project;
      conflicts        (issue, blocker) pairs placed out of order (`conflicts`);
      stale            claimed issues (In progress, or labelled status:in-progress) with no activity
                       on the issue or a PR that closes it for `stale_hours`: the lease is over;
      ready_blocked    Ready issues with an open blocker or a `decision`;
      review_no_pr     In review issues (or labelled status:ready-for-review) with no open PR that
                       closes them;
      closed_not_done  closed project issues whose Status isn't Done;
      open_done        open project issues whose Status is Done: the Auto-close issue workflow closes
                       an issue when it is set to Done, so one here is about to be closed, or was
                       reopened;
      pr_no_handoff    open PRs of `prs` (the project's, `project_prs`) by another author that are
                       claimed (In Progress or In Review) but neither in Handoff nor Float (FLOW.md);
      float_mergeable  Float PRs labelled `mergeable`: a Float PR is never merged;
      float_stale      Float PRs whose head commit is older than `FLOAT_STALE_DAYS` while main has
                       moved since (`main_at`, when main's head commit was made): due a rebase.
    """
    open_rows = [r for r in rows if r.get("state", "OPEN") == "OPEN"]
    open_prs = [p for p in prs if p.get("state", "OPEN") == "OPEN"]
    closed_rows = [r for r in rows if r.get("state", "OPEN") != "OPEN"]
    inside = {r["number"] for r in open_rows}
    milestones = {r["milestone"] for r in open_rows if not r["epic"] and r["milestone"]}
    old = now - datetime.timedelta(hours=stale_hours)

    def at(t):
        return datetime.datetime.fromisoformat(t.replace("Z", "+00:00"))

    # Claims and activity, from the project and the repository's issues together.
    seen = {}
    for i in repo_open:
        seen[i["number"]] = {"labels": list(i["labels"]), "times": [i["updatedAt"]]}
    for r in open_rows:
        s = seen.setdefault(r["number"], {"labels": [], "times": []})
        s["labels"] += r.get("labels") or []
        s["queue"] = r.get("queue")
        s["times"] += [r.get("updated")] + [p.get("updated") for p in r.get("prs") or []]
    by_row = {r["number"]: r for r in open_rows}

    def idle(s):
        times = [at(t) for t in s["times"] if t]
        return bool(times) and max(times) < old

    return {
        "missing": sorted(i["number"] for i in repo_open if i["number"] not in inside),
        "no_kind": [r["number"] for r in open_rows if not r.get("kind")],
        "no_task": [r["number"] for r in open_rows if r["epic"] and r["milestone"] not in milestones],
        "conflicts": conflicts(open_rows, derive(open_rows)),
        "stale": sorted(n for n, s in seen.items() if claim_state(s) == "progress" and idle(s)),
        "ready_blocked": [r["number"] for r in open_rows
                          if r.get("queue") == "ready" and (r["blockers"] or "decision" in (r.get("labels") or ()))],
        "review_no_pr": sorted(n for n, s in seen.items() if n in by_row and claim_state(s) == "review"
                               and not any(p["state"] == "OPEN" for p in by_row[n].get("prs") or [])),
        "closed_not_done": [r["number"] for r in closed_rows if r.get("queue") != "done"],
        "open_done": [r["number"] for r in open_rows if r.get("queue") == "done"],
        "pr_no_handoff": sorted(p["number"] for p in open_prs if p.get("author") and p["author"] != OWNER
                                and claim_state(p) and not (parked(p) or floating(p)
                                                            or HANDOFF in (p.get("labels") or ()))),
        "float_mergeable": sorted(p["number"] for p in open_prs if floating(p) and MERGEABLE in (p.get("labels") or ())),
        "float_stale": sorted(p["number"] for p in open_prs if floating(p) and p.get("head_at") and main_at
                              and at(p["head_at"]) < now - datetime.timedelta(days=FLOAT_STALE_DAYS)
                              and at(main_at) > at(p["head_at"])),
    }


def show_parked(work, now):
    """Prints `parked_work`'s stacks (each PR: its state, author, mergeability, age and branches) and
    issues."""
    def age(t):
        return f"{max(0, (now - datetime.datetime.fromisoformat(t.replace('Z', '+00:00'))).days)}d" if t else "?"

    for st in work["stacks"]:
        print(f"stack on {st['base']}" + ("" if st["main"] else " (not main)") + f": {len(st['prs'])} PR" + ("" if len(st["prs"]) == 1 else "s"))
        for p in st["prs"]:
            where = "" if p.get("item") else "  (not in the project)"
            print(f"  #{p['number']:<5} {(p['parked'] or '-').capitalize():8} {p.get('author') or '?':10} "
                  f"{(p.get('mergeable') or '?').lower():11} {age(p.get('created')):>5}  {p['base']} <- {p['head']}  "
                  f"{p['title']}{where}")
    for r in work["issues"]:
        print(f"issue #{r['number']:<5} {r['parked'].capitalize():8} {r.get('status') or '(no Status)':12} {r['title']}")
    print(f"{len(work['prs'])} PRs and {len(work['issues'])} issues in Handoff or Float")


def repo_open_issues():
    """The repository's open issues, for `audit`."""
    out = subprocess.run(["gh", "issue", "list", "-R", f"{OWNER}/{REPO}", "--state", "open", "--limit", "5000",
                          "--json", "number,labels,updatedAt"], capture_output=True, text=True, check=True).stdout
    got = json.loads(out)
    if len(got) >= 5000:
        sys.exit("schedule.py audit: 5000 open issues, at gh's --limit; raise it")
    return [{"number": i["number"], "labels": [l["name"] for l in i["labels"]], "updatedAt": i["updatedAt"]}
            for i in got]


AUDIT_NAMES = {"missing": "open issues not in the project", "no_kind": "project issues with no Kind",
               "no_task": "epics with no open task in the project", "conflicts": "issues placed before a blocker",
               "stale": f"claimed, with no activity for {LEASE_HOURS} hours",
               "ready_blocked": "Ready, but blocked or awaiting a decision",
               "review_no_pr": "In review, with no open PR that closes it",
               "closed_not_done": "closed, but Status isn't Done",
               "open_done": "open, but Status is Done, which closes the issue (Auto-close issue)",
               "pr_no_handoff": "another author's PR claimed outside Handoff or Float",
               "float_mergeable": "Float PRs labelled mergeable (a Float PR is never merged)",
               "float_stale": f"Float PRs not rebased for {FLOAT_STALE_DAYS} days while main moved"}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list")
    sub.add_parser("json")
    sub.add_parser("check", help="resolve the repository, project and fields this tool names: exit 1 if one "
                                 "is missing, 2 if GitHub can't be asked")
    s = sub.add_parser("sync")
    a = sub.add_parser("add")
    a.add_argument("number", type=int)
    a.add_argument("--kind", choices=KINDS, help="the share of the budget its work counts in")
    k = sub.add_parser("kind")
    k.add_argument("number", type=int)
    k.add_argument("kind", choices=KINDS)
    au = sub.add_parser("audit", help="list what keeps the schedule from showing the work (changes nothing)")
    au.add_argument("--strict", action="store_true", help="exit 1 if anything is listed")
    nx = sub.add_parser("next", help="the first item that can start: the first Ready one once Status has Ready")
    nx.add_argument("--kind", choices=KINDS)
    sub.add_parser("setup", help=f"create the {AGENT!r} field if it is missing, and name the Status options")
    cl = sub.add_parser("claim", help="claim an issue for a session: Status In progress, Agent, a claim comment")
    cl.add_argument("number", type=int)
    cl.add_argument("--agent", required=True, metavar="REF", help="the session's short ref")
    cl.add_argument("--branch", required=True, help="the branch, crutcher/<ref>/<name>")
    cl.add_argument("--layers", metavar="TEXT", help="the planned layers")
    cl.add_argument("--session", metavar="URL", help="the session URL (default: $CLAUDE_SESSION_URL)")
    cl.add_argument("--force", action="store_true", help="take over a claim another session holds")
    rv = sub.add_parser("review", help="the claim's PR is up: Status In review")
    rv.add_argument("number", type=int)
    rl = sub.add_parser("release", help="give a claim back: Agent cleared, Status Ready (or Todo)")
    rl.add_argument("number", type=int)
    rl.add_argument("--reason", metavar="TEXT", help="said in the release comment")
    ho = sub.add_parser("handoff", help="list the Handoff and Float items, PRs by stack: the plan step's triage input")
    ho.add_argument("--add", action="store_true", help="add their PRs that the project lacks to it")
    mg = sub.add_parser("migrate-status", help="move claims from the status:* labels onto Status, and mark "
                                               "the top qualifying items Ready (a dry run without --apply)")
    mg.add_argument("--apply", action="store_true", help="make the changes (one write a second)")
    mg.add_argument("--ready", type=int, default=READY_LIMIT, metavar="N",
                    help=f"leave at most N items Ready (default {READY_LIMIT})")
    m = sub.add_parser("move")
    m.add_argument("number", type=int)
    where = m.add_mutually_exclusive_group(required=True)
    where.add_argument("--after", type=int)
    where.add_argument("--first", action="store_true")
    for p in (s, a, m):
        p.add_argument("--per-iteration", type=int, default=PER_ITERATION, metavar="N",
                       help=f"open tasks per iteration (default {PER_ITERATION})")
    args = parser.parse_args(argv)
    if getattr(args, "per_iteration", 1) < 1:
        parser.error("--per-iteration must be at least 1")
    if args.command == "check":
        try:
            missing = check()
        except (OSError, SystemExit) as e:
            print(f"schedule.py check: GitHub can't be asked: {e}", file=sys.stderr)
            return 2
        for name in missing:
            print(f"schedule.py check: no {name}", file=sys.stderr)
        return 1 if missing else 0
    if args.command == "setup":
        for line in setup():
            print(line)
        return 0
    proj = project()
    if args.command == "list":
        show(scheduled(proj))
    elif args.command == "json":
        json.dump([{k: r[k] for k in ("place", "rank", "number", "title", "iteration", "iteration_start", "kind",
                                      "status", "agent", "url")}
                   for r in scheduled(proj)], sys.stdout, indent=1)
        print()
    elif args.command == "audit":
        found = audit(items(proj), repo_open_issues(), datetime.datetime.now(datetime.timezone.utc),
                      prs=project_prs(proj), main_at=main_moved_at())
        for key, name in AUDIT_NAMES.items():
            got = found[key]
            shown = (", ".join(f"#{a} before #{b}" for a, b in got) if key == "conflicts"
                     else " ".join(f"#{a}" for a in got))
            print(f"{len(got):4}  {name}" + (f": {shown}" if got else ""))
        if args.strict and any(found.values()):
            return 1
    elif args.command == "sync":
        report(proj, sync(proj, per=args.per_iteration), True)
    elif args.command == "kind":
        set_kind(proj, find(items(proj), args.number)["item"], args.kind)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "next":
        row = next_item(scheduled(proj), args.kind, ready="ready" in proj["statuses"])
        if row is None:
            print("nothing can start" + (f" of kind {args.kind}" if args.kind else ""))
            return 1
        show([row])
    elif args.command == "add":
        result = add(proj, args.number, args.per_iteration, args.kind)
        if result:
            report(proj, result, False)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "claim":
        print(claim(proj, args.number, args.agent, args.branch, args.layers, args.session, args.force))
    elif args.command == "review":
        review(proj, args.number)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "release":
        release(proj, args.number, args.reason)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "handoff":
        now = datetime.datetime.now(datetime.timezone.utc)
        work = parked_work(items(proj), project_prs(proj), open_prs())
        show_parked(work, now)
        if args.add:
            for p in work["prs"]:
                if not p.get("item"):
                    graphql("""mutation($p: ID!, $c: ID!) { addProjectV2ItemById(input: {projectId: $p, contentId: $c})
                      { item { id } } }""", p=proj["id"], c=p["issue"])
                    print(f"#{p['number']}: added to the project")
    elif args.command == "migrate-status":
        if labels_mark_claims(proj):
            sys.exit(f"schedule.py migrate-status: the {STATUS!r} field needs its Ready and In review options first")
        issues = items(proj)
        rows = issues + project_prs(proj)
        plan = plan_migration(rows, labelled_issues(),
                              issue_details([r["number"] for r in issues if r["state"] == "OPEN"]), args.ready,
                              options=set(proj["statuses"]))
        migrate_status(proj, rows, plan, args.apply)
        for key, name in (("ready", "made Ready"), ("no_agent", "in progress, no session ref in a claim comment"),
                          ("comment_claims", "claimed by a comment only, left out of Ready"),
                          ("outside", "labelled, but not in the project")):
            print(f"{len(plan[key]):4}  {name}" + (": " + " ".join(f"#{n}" for n in plan[key]) if plan[key] else ""))
        print(f"{len(plan['changes']):4}  changes" + ("" if args.apply else " (a dry run: --apply makes them)"))
    elif args.command == "move":
        report(proj, move(proj, args.number, None if args.first else args.after, args.per_iteration), False)
        show([r for r in scheduled(proj) if r["number"] == args.number])


if __name__ == "__main__":
    sys.exit(main())
