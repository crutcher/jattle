#!/usr/bin/env python3
"""The forward trajectory of Verne's plan, as one JSON file for the trajectory console (#1327, layer 4).

Everything here is derived from GitHub: the "Verne schedule" project (rank, Kind, Status, iteration),
the issues (milestones, labels, blockers, layer sub-issues), the planning log (#1340) and the close
rate. Nothing is stored in the repository (docs/PLANNING.md). A plan step runs this and republishes
the console; between plan steps the console is not refreshed.

    python3 tools/python/trajectory.py build/trajectory/trajectory.json
"""

import datetime
import json
import os
import re
import statistics
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import schedule  # noqa: E402

OWNER, REPO = schedule.OWNER, schedule.REPO
PLAN_LOG = 1340
# Issue types (#1327 layer 3c): standing issues that are never work are type Log, and reports against
# Julia or Rattle are type Upstream report, whose label says which upstream. The sets below are the
# fallback for an issue whose type isn't set.
LOG_TYPE, UPSTREAM_TYPE = "Log", "Upstream report"
LOGS = {39, 246, PLAN_LOG}
UPSTREAM = {"upstream-julia": "julia", "upstream-rattle": "rattle"}


def type_name(issue):
    """An issue's type name, or None: from GraphQL's `issueType` or `gh --json issueType`."""
    return (issue.get("issueType") or {}).get("name") or issue.get("type")


def is_log(issue):
    """Whether an issue is a log: type Log, or with no type, one of `LOGS`."""
    kind = type_name(issue)
    return kind == LOG_TYPE if kind else issue["number"] in LOGS


def upstream_of(issue, labels):
    """Which upstream an issue reports against ("julia" or "rattle"), or None if it isn't an upstream
    report: type Upstream report, or with no type, an `upstream-*` label. The label says which; a
    report with no such label counts as Julia's."""
    which = [UPSTREAM[l] for l in labels if l in UPSTREAM]
    kind = type_name(issue)
    if kind:
        return (which or ["julia"])[0] if kind == UPSTREAM_TYPE else None
    return which[0] if which else None
SHOWN_LABELS = ("decision", "epic", "bug", "parsimony", "proof-debt", "findability")
RATE_DAYS = 14


def gh_json(*args):
    out = subprocess.run(["gh", *args], capture_output=True, text=True)
    if out.returncode:
        sys.exit(f"trajectory.py: gh {' '.join(args[:3])} failed: {out.stderr.strip()}")
    return json.loads(out.stdout)


def project_items(proj):
    """Every issue in the project, in rank order, with what the console shows."""
    out, after = [], None
    while True:
        data = schedule.graphql("""query($id: ID!, $after: String) { node(id: $id) { ... on ProjectV2 {
          items(first: 100, after: $after, orderBy: {field: POSITION, direction: ASC}) {
            pageInfo { hasNextPage endCursor }
            nodes {
              rank: fieldValueByName(name: "Rank") { ... on ProjectV2ItemFieldNumberValue { number } }
              kind: fieldValueByName(name: "Kind") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
              status: fieldValueByName(name: "Status") { ... on ProjectV2ItemFieldSingleSelectValue { name } }
              content { ... on Issue { number title state url createdAt closedAt issueType { name } milestone { title }
                labels(first: 30) { nodes { name } }
                parent { number }
                subIssues(first: 50) { nodes { number title state url } }
                blockedBy(first: 50) { nodes { number state repository { nameWithOwner } } } } } } } } } }""",
                                  id=proj["id"], **({"after": after} if after else {}))
        page = data["node"]["items"]
        for node in page["nodes"]:
            issue = node.get("content") or {}
            if "number" not in issue:
                continue
            labels = [l["name"] for l in (issue.get("labels") or {}).get("nodes", [])]
            out.append({
                "number": issue["number"], "title": issue["title"], "url": issue["url"], "type": type_name(issue),
                "open": issue["state"] == "OPEN", "created": issue["createdAt"],
                "rank": (node.get("rank") or {}).get("number"),
                "kind": (node.get("kind") or {}).get("name"),
                "status": (node.get("status") or {}).get("name"),
                "milestone": (issue.get("milestone") or {}).get("title"),
                "labels": labels,
                "parent": (issue.get("parent") or {}).get("number"),
                "layers": [{"number": s["number"], "title": s["title"], "url": s["url"], "done": s["state"] != "OPEN"}
                           for s in (issue.get("subIssues") or {}).get("nodes", [])],
                "blockers": sorted(b["number"] for b in (issue.get("blockedBy") or {}).get("nodes", [])
                                   if b["state"] == "OPEN" and b["repository"]["nameWithOwner"] == f"{OWNER}/{REPO}"),
            })
        if not page["pageInfo"]["hasNextPage"]:
            return out
        after = page["pageInfo"]["endCursor"]


def close_rate(closed, today, days=RATE_DAYS):
    """Issues closed on each of the last `days` full days (from the first close on, if later), oldest
    first, and the weekly rate: seven times the median day, with the lower and upper quartile days as
    its range. `closed` holds closing dates."""
    first = min(closed) if closed else today
    start = max(today - datetime.timedelta(days=days), first)
    span = [start + datetime.timedelta(days=k) for k in range((today - start).days)]
    counts = [sum(1 for c in closed if c == d) for d in span]
    if len(counts) >= 2:
        q = statistics.quantiles(counts, n=4, method="inclusive")
        low, high = q[0], q[2]
    else:
        low = high = counts[0] if counts else 0
    week = lambda x: round(7 * x, 1)
    return {"days": [{"date": d.isoformat(), "closed": n} for d, n in zip(span, counts)],
            "mid": week(statistics.median(counts)) if counts else 0, "low": week(low), "high": week(high)}


def queued_work(c):
    """Whether a closed issue counts toward the close rate: completed, not an upstream report or a
    log, and open at least a day. Issues filed and closed in one session are smaller than what waits
    in the queue, and counting them made the whole queue look a week long."""
    def at(t):
        return datetime.datetime.fromisoformat(t.replace("Z", "+00:00"))
    waited = at(c["closedAt"]) - at(c["createdAt"]) >= datetime.timedelta(days=1)
    return (c.get("stateReason") == "COMPLETED" and waited and not is_log(c)
            and not upstream_of(c, [l["name"] for l in c["labels"]]))


def units(item):
    """How much of the queue an issue is: its open layers, or one if it has none."""
    return max(1, sum(1 for l in item["layers"] if not l["done"]))


def forecast(items, rate, today):
    """Each ranked item's place in the queue and the range of dates by which it should be done,
    from the close rate: the fast end at the upper quartile, the slow end at the lower one."""
    done_before = 0
    for item in items:
        done_before += units(item)
        fast, slow = rate["high"], rate["low"]
        item["queue"] = done_before
        item["eta"] = None if not fast else {
            "from": (today + datetime.timedelta(weeks=done_before / fast)).isoformat(),
            "to": None if not slow else (today + datetime.timedelta(weeks=done_before / slow)).isoformat()}
    return items


STEP = re.compile(r"^##\s*Plan step\s+(\d+)\s*(?:\(([^)]*)\))?\s*:?\s*(.*)$", re.M)


def plan_steps(comments):
    """The planning log's steps, newest first: number, date, title, link and its first paragraph."""
    out = []
    for c in comments:
        m = STEP.search(c["body"])
        if not m:
            continue
        rest = c["body"][m.end():].strip().split("\n\n")[0].strip()
        out.append({"n": int(m.group(1)), "date": m.group(2) or c["createdAt"][:10], "title": m.group(3).strip(),
                    "at": c["createdAt"], "url": c["url"], "lead": rest[:400]})
    return sorted(out, key=lambda s: s["n"], reverse=True)


def state_of(item):
    """The queue state the console shows: the project's Status, read with the older label."""
    status = (item["status"] or "").lower()
    if "decision" in item["labels"]:
        return "decision"
    claimed = schedule.claim_state({"queue": schedule.queue_state(status), "labels": item["labels"]})
    if claimed:
        return claimed
    if item["blockers"]:
        return "blocked"
    if status == "ready":
        return "ready"
    return "backlog"


def build(today=None):
    today = today or datetime.date.today()
    proj = schedule.project()
    every = project_items(proj)
    open_items = [i for i in every if i["open"]]
    upstream = {name: [] for name in UPSTREAM.values()}
    queue = []
    open_numbers = {i["number"] for i in open_items}
    for item in open_items:
        which = upstream_of(item, item["labels"])
        if which:
            upstream[which].append({"number": item["number"], "title": item["title"], "url": item["url"]})
        elif is_log(item) or (item["parent"] in open_numbers):
            continue  # a log, or a layer shown under its parent
        else:
            queue.append(item)
    since = (today - datetime.timedelta(days=RATE_DAYS)).isoformat()
    closed = gh_json("issue", "list", "-R", f"{OWNER}/{REPO}", "--state", "closed", "--limit", "3000",
                     "--search", f"closed:>={since}", "--json", "number,createdAt,closedAt,stateReason,labels,issueType")
    closed_dates = [datetime.date.fromisoformat(c["closedAt"][:10]) for c in closed if queued_work(c)]
    rate = close_rate(closed_dates, today)
    forecast(queue, rate, today)
    log = gh_json("issue", "view", str(PLAN_LOG), "-R", f"{OWNER}/{REPO}", "--json", "comments")
    repo_open = schedule.repo_open_issues()
    found = schedule.audit(schedule.items(proj), repo_open, datetime.datetime.now(datetime.timezone.utc))
    milestones = [{"title": m["title"], "open": m["open_issues"], "closed": m["closed_issues"], "due": m.get("due_on")}
                  for m in gh_json("api", f"repos/{OWNER}/{REPO}/milestones?state=all&per_page=100")]
    return {
        "generated": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="minutes"),
        "today": today.isoformat(),
        "rate": rate,
        "steps": plan_steps(log["comments"]),
        "queue": [{
            "number": i["number"], "title": i["title"], "url": i["url"], "kind": i["kind"],
            "milestone": i["milestone"], "state": state_of(i), "blockers": i["blockers"],
            "labels": [l for l in i["labels"] if l in SHOWN_LABELS],
            "layers": i["layers"], "queue": i["queue"], "eta": i["eta"]} for i in queue],
        "upstream": upstream,
        "milestones": sorted(milestones, key=lambda m: (m["title"][0], int(re.sub(r"\D", "", m["title"].split()[0]) or 0))),
        "health": {k: {"label": schedule.AUDIT_NAMES[k], "items": [list(x) if isinstance(x, tuple) else x for x in v]}
                   for k, v in found.items()},
    }


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    path = argv[0] if argv else "build/trajectory/trajectory.json"
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    data = build()
    with open(path, "w") as f:
        json.dump(data, f, indent=None, separators=(",", ":"))
    print(f"{path}: {len(data['queue'])} queued, {sum(len(v) for v in data['upstream'].values())} upstream, "
          f"{len(data['steps'])} plan steps, rate {data['rate']['low']}-{data['rate']['high']}/week")


if __name__ == "__main__":
    main()
