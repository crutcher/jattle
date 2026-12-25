#!/usr/bin/env python3
"""The forward trajectory of Verne's plan, as one JSON file for the trajectory console (#1327, layer 4).

Everything here is derived from GitHub: the "Verne schedule" project (rank, Kind, Status, iteration),
the issues (milestones, labels, blockers, layer sub-issues, domains and areas), the "Domain map" issue,
the merged pull requests, the planning log (#1340) and the close rate. Nothing is stored in the
repository (docs/PLANNING.md). A plan step runs this and republishes the console; between plan steps
the console is not refreshed.

    python3 tools/python/trajectory.py build/trajectory/trajectory.json
"""

import datetime
import json
import os
import random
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
    its range; `day` holds the same per day (the console shows days). `closed` holds closing dates."""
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
    mid = statistics.median(counts) if counts else 0
    return {"days": [{"date": d.isoformat(), "closed": n} for d, n in zip(span, counts)],
            "mid": week(mid), "low": week(low), "high": week(high),
            "day": {"mid": round(mid, 1), "low": round(low, 1), "high": round(high, 1)}}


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


# The ETA estimate (#1687): a Monte Carlo resampling of the window's daily throughput, recomputed on
# every build. Each trial first resamples the window's days (with replacement), which stands for how
# fast the coming weeks might be given what was seen, then draws each future day's throughput from
# that resampled window until the queue is done. The first draw carries the uncertainty of the rate
# itself, which falls as the window holds more days and as its days agree; the second, the day-to-day
# noise. An ETA is the 10th, 50th and 90th percentile of the trials' completion days.
TRIALS = 2000
SEED = 1
PERCENTILES = (10, 50, 90)
HORIZON_DAYS = 730
MIN_HISTORY_DAYS = 3
MIN_HISTORY_UNITS = 5


def history_check(counts, min_days=MIN_HISTORY_DAYS, min_units=MIN_HISTORY_UNITS):
    """Whether the window's daily counts are enough to estimate from: at least `min_days` days and
    `min_units` units closed in them. A summary of the window either way: days, units, the mean day
    and its standard deviation."""
    n, total = len(counts), sum(counts)
    return {"days": n, "units": total, "mean": round(total / n, 2) if n else 0,
            "sd": round(statistics.pstdev(counts), 2) if n else 0,
            "enough": n >= min_days and total >= min_units}


def percentile(sorted_days, p):
    """The `p`th percentile of the sorted trial days by nearest rank; None (beyond the horizon) where
    that trial never finished."""
    return sorted_days[max(0, min(len(sorted_days) - 1, -(-p * len(sorted_days) // 100) - 1))]


def simulate(counts, thresholds, trials=TRIALS, seed=SEED, horizon=HORIZON_DAYS):
    """For each of `thresholds` (cumulative units of work, ascending), the sorted days on which each
    trial reaches it, None for a trial that doesn't within `horizon` days (sorted last). `counts` are
    the window's units closed a day. Deterministic for a given `seed`."""
    rng = random.Random(seed)
    out = [[] for _ in thresholds]
    n = len(counts)
    for _ in range(trials):
        window = [counts[rng.randrange(n)] for _ in range(n)] if n else []
        got, day, cum, k = [None] * len(thresholds), 0, 0, 0
        if sum(window):
            while k < len(thresholds) and day < horizon:
                day += 1
                cum += window[rng.randrange(n)]
                while k < len(thresholds) and cum >= thresholds[k]:
                    got[k], k = day, k + 1
        for i, d in enumerate(got):
            out[i].append(d)
    big = horizon + 1
    return [sorted(ds, key=lambda d: big if d is None else d) for ds in out]


def eta_of(days, today):
    """The ETA from a threshold's sorted trial days: the 10th, 50th and 90th percentile days as dates
    (`from`, `mid`, `to`) and as days from `today` (`days_from`, `days_mid`, `days_to`). A percentile
    beyond the horizon is None; with the median beyond it too, None."""
    lo, mid, hi = (percentile(days, p) for p in PERCENTILES)
    if mid is None:
        return None
    at = lambda d: d is not None and (today + datetime.timedelta(days=d)).isoformat()
    return {"from": at(lo), "mid": at(mid), "to": at(hi) or None,
            "days_from": lo, "days_mid": mid, "days_to": hi}


def forecast(items, counts, today, trials=TRIALS, seed=SEED):
    """Each ranked item's place in the queue (cumulative units, in rank order: `units`) and its ETA
    (`eta_of`) from the window's daily counts; no ETA for any item when the window is too short
    (`history_check`). Returns the history summary."""
    done_before = 0
    for item in items:
        done_before += units(item)
        item["queue"] = done_before
    hist = history_check(counts)
    days = simulate(counts, [i["queue"] for i in items], trials, seed) if hist["enough"] and items else []
    for item, ds in zip(items, days or [None] * len(items)):
        item["eta"] = eta_of(ds, today) if ds else None
    return hist


MILESTONE_CODE = re.compile(r"^\s*([A-Za-z]+\d+)\b\s*[:.\-\u2013\u2014]?\s*(.*)$", re.S)
NAME_BREAK = re.compile(r"\s+[\u2013\u2014-]\s+|:\s|;\s|,\s|\s\(")
SHORT_WORDS = 5


def short_name(title, description=""):
    """A milestone's short human name, for the console's labels: its title after the code ("M9
    Parametric types", "M9: Parametric types" -> "Parametric types"), cut at a dash, colon, comma or
    parenthesis when that leaves more than `SHORT_WORDS` words. With no name in the title, the first
    clause of the description, if short enough; else the code (or the whole title, with no code)."""
    m = MILESTONE_CODE.match(title or "")
    code, name = (m.group(1), m.group(2).strip()) if m else ((title or "").strip(), "")
    if not m and code:
        return code
    if not name:
        lead = NAME_BREAK.split((description or "").strip().split("\n")[0], maxsplit=1)[0].strip().rstrip(".")
        name = lead if lead and len(lead.split()) <= SHORT_WORDS else ""
    if len(name.split()) > SHORT_WORDS:
        name = NAME_BREAK.split(name, maxsplit=1)[0].strip()
    return name or code


def milestone_etas(milestones, queue, hist):
    """Each milestone with its ETA: the ETA of its last item in the ranked queue, since the queue is
    worked in rank order. `status` says which: "done" (no open issues), "unqueued" (open issues, none of
    them ranked in the queue), "history" (too little history to estimate: `history_check`), "beyond"
    (the median trial doesn't finish within the horizon) or "eta". `left` is the units of its queued
    items, `queue` its last item's place, `short` its short name (`short_name`)."""
    last, left = {}, {}
    for i in queue:
        if i.get("milestone"):
            last[i["milestone"]] = i
            left[i["milestone"]] = left.get(i["milestone"], 0) + units(i)
    out = []
    for m in milestones:
        it = last.get(m["title"])
        row = {**m, "short": short_name(m["title"], m.get("description")), "left": left.get(m["title"], 0), "queue": it and it["queue"],
               "last": it and it["number"], "eta": it and it.get("eta")}
        row["status"] = ("done" if not m["open"] else "unqueued" if not it else "history" if not hist["enough"]
                         else "eta" if row["eta"] else "beyond")
        out.append(row)
    return out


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


NOW_STATES = ("progress", "review", "decision")
NEXT_COUNT = 10
SOON_COUNT = 2


def bands(states):
    """Each queue item's band, from `states`, a list of (number, state) in rank order: "now" (claimed,
    in review or waiting on a decision), "next" (the first `NEXT_COUNT` unblocked items after those),
    "soon" (the `SOON_COUNT` unblocked items after Next) or "later". The console's columns and the
    domain view's "scheduled in this work" (now, next and soon) both read this."""
    out, nexts, soons = {}, 0, 0
    for number, state in states:
        if state in NOW_STATES:
            out[number] = "now"
        elif state == "blocked":
            out[number] = "later"
        elif nexts < NEXT_COUNT:
            out[number], nexts = "next", nexts + 1
        elif soons < SOON_COUNT:
            out[number], soons = "soon", soons + 1
        else:
            out[number] = "later"
    return out


HORIZON = ("now", "next", "soon")

# The domain view (#1327): domains are a Julia surface map plus tooling domains, listed with their
# expected size in layers in the "Domain map" issue; each issue carries one `domain:<id>` label.
DOMAIN_MAP_TITLE = "Domain map"
DOMAIN_BLOCK = re.compile(r"^```[ \t]*domains[ \t]*\n(.*?)^```", re.M | re.S)
UNASSIGNED = "unassigned"
NO_AREA = "(no area)"


def domain_map(body):
    """The domains in a Domain map issue's body: the JSON array in its fenced `domains` block, each
    with id, name, group ("julia" or "tooling"), expected (layers), summary and basis. [] if the body
    has no such block."""
    m = DOMAIN_BLOCK.search(body or "")
    if not m:
        return []
    out = []
    for d in json.loads(m.group(1)):
        out.append({"id": str(d["id"]), "name": d.get("name") or d["id"], "group": d.get("group") or "tooling",
                    "expected": int(d.get("expected") or 0), "summary": d.get("summary") or "",
                    "basis": d.get("basis") or ""})
    return out


REF = re.compile(r"(?<![\w/&])#(\d+)\b")
BODY_REF = re.compile(r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|part of|for|of)\s+#(\d+)\b", re.I)


def pr_refs(pr, known):
    """The issues in `known` that a merged PR is a layer of: those its title names (`#N` as a whole
    token); if its title names none, those its body closes, fixes or resolves, or names as "part of",
    "for" or "of" (#1224's "Layer 4a of #1224"). A body's passing mentions ("see #1340") don't count,
    so a PR is not a layer of every issue it cites."""
    title = {int(n) for n in REF.findall(pr.get("title") or "")} & known
    if title:
        return title
    return {int(n) for n in BODY_REF.findall(pr.get("body") or "")} & known


def is_epic(issue):
    return issue.get("type") == "Epic" or "epic" in issue["labels"]


def chunks_of(issues):
    """The chunks, by number, and which chunk each layer sub-issue belongs to. A chunk is one planned
    stack: an issue that is work (not a log or an upstream report), not an epic (a container of
    chunks), not closed as not planned, and not a layer (a sub-issue of a non-epic issue)."""
    by = {i["number"]: i for i in issues}
    chunks, layer_of = {}, {}
    for i in issues:
        if is_log(i) or upstream_of(i, i["labels"]) or is_epic(i) or i.get("reason") in ("NOT_PLANNED", "DUPLICATE"):
            continue
        parent = by.get(i.get("parent"))
        if parent and not is_epic(parent):
            continue
        chunks[i["number"]] = i
    for n, i in chunks.items():
        for s in i["subs"]:
            layer_of[s["number"]] = n
    return chunks, layer_of


def domain_of(issue):
    """An issue's domain id from its `domain:<id>` label, or None."""
    return next((l.split(":", 1)[1] for l in issue["labels"] if l.startswith("domain:")), None)


def areas_of(issue):
    return sorted(l for l in issue["labels"] if l.startswith("area:")) or [NO_AREA]


def domains(dmap, issues, prs, band, queue_info):
    """The domain view: each domain of `dmap` (plus Unassigned, for chunks with no domain label or one
    not in the map) with its layers done, scheduled (open chunks in the horizon: Now, Next and Soon),
    pending (other open chunks) and unplanned (what the expected size leaves), and its chunks by area.

    `issues` are every issue, normalized (number, title, url, open, reason, type, labels, parent,
    subs, closed); `prs` the merged PRs (number, title, body, url, mergedAt); `band` a queue item's
    band by number (`bands`); `queue_info` a queue item's rank position and forecast by number."""
    chunks, layer_of = chunks_of(issues)
    prs_of = {n: [] for n in chunks}
    for pr in sorted(prs, key=lambda p: p.get("mergedAt") or ""):
        for n in {layer_of.get(r, r) for r in pr_refs(pr, set(chunks) | set(layer_of))}:
            prs_of[n].append({"number": pr["number"], "title": pr["title"], "url": pr["url"]})
    ids = [d["id"] for d in dmap]
    dom_of = {n: (domain_of(i) if domain_of(i) in ids else UNASSIGNED) for n, i in chunks.items()}

    def done_layers(i):
        return max(len(prs_of[i["number"]]), sum(1 for s in i["subs"] if s["done"]),
                   0 if i["open"] else 1)

    closed_sizes = {}
    for n, i in chunks.items():
        if not i["open"]:
            closed_sizes.setdefault(dom_of[n], []).append(done_layers(i))
    every = [s for v in closed_sizes.values() for s in v]
    fallback = statistics.mean(every) if every else 1

    def mean_of(d):
        sizes = closed_sizes.get(d)
        return max(1, round(statistics.mean(sizes) if sizes else fallback))

    rows = {}
    for n, i in chunks.items():
        d = dom_of[n]
        done = done_layers(i)
        left = sum(1 for s in i["subs"] if not s["done"]) if i["open"] else 0
        estimated = bool(i["open"] and not left)
        if estimated:
            left = max(1, mean_of(d) - done)
        state = "done" if not i["open"] else "scheduled" if band.get(n) in HORIZON else "pending"
        info = queue_info.get(n) or {}
        rows.setdefault(d, []).append({
            "number": n, "title": i["title"], "url": i["url"], "state": state, "band": band.get(n),
            "layers_done": done, "layers_left": left, "estimated": estimated, "areas": areas_of(i),
            "prs": prs_of[n], "subissues": [{k: s[k] for k in ("number", "title", "url", "done")} for s in i["subs"]],
            "rank": info.get("queue"), "eta": info.get("eta"), "closed": i.get("closed")})
    out = []
    shown = dmap + ([{"id": UNASSIGNED, "name": "Unassigned", "group": "unassigned", "expected": 0,
                      "summary": "Work with no domain label, or one not in the Domain map.", "basis": ""}]
                    if rows.get(UNASSIGNED) else [])
    order = {"scheduled": 0, "pending": 1, "done": 2}
    for d in shown:
        cs = rows.get(d["id"], [])
        # Open chunks by rank (unranked last), then done ones, newest first.
        cs.sort(key=lambda c: c["closed"] or "", reverse=True)
        cs.sort(key=lambda c: (order[c["state"]], c["rank"] if c["rank"] is not None else float("inf")))
        done = sum(c["layers_done"] for c in cs)
        scheduled = sum(c["layers_left"] for c in cs if c["state"] == "scheduled")
        pending = sum(c["layers_left"] for c in cs if c["state"] == "pending")
        areas = {}
        for c in cs:
            areas.setdefault(c["areas"][0], []).append(c)
        out.append({**d, "done": done, "scheduled": scheduled, "pending": pending,
                    "unplanned": max(0, d["expected"] - done - scheduled - pending),
                    "over": done + scheduled + pending > d["expected"],
                    "mean": mean_of(d["id"]), "chunks": len(cs),
                    "areas": [{"area": a, "chunks": areas[a]}
                              for a in sorted(areas, key=lambda a: (a == NO_AREA, a))]})
    return out


def repo_issues():
    """Every issue in the repository, open and closed, normalized for `domains`."""
    out, after = [], None
    while True:
        data = schedule.graphql("""query($owner: String!, $repo: String!, $after: String) {
          repository(owner: $owner, name: $repo) { issues(first: 100, after: $after, states: [OPEN, CLOSED]) {
            pageInfo { hasNextPage endCursor }
            nodes { number title state stateReason url closedAt issueType { name }
              labels(first: 40) { nodes { name } } parent { number }
              subIssues(first: 50) { nodes { number title state url } } } } } }""",
                                owner=OWNER, repo=REPO, **({"after": after} if after else {}))
        page = data["repository"]["issues"]
        for i in page["nodes"]:
            out.append({"number": i["number"], "title": i["title"], "url": i["url"], "open": i["state"] == "OPEN",
                        "reason": i.get("stateReason"), "type": type_name(i), "closed": i.get("closedAt"),
                        "labels": [l["name"] for l in i["labels"]["nodes"]],
                        "parent": (i.get("parent") or {}).get("number"),
                        "subs": [{"number": s["number"], "title": s["title"], "url": s["url"], "done": s["state"] != "OPEN"}
                                 for s in i["subIssues"]["nodes"]]})
        if not page["pageInfo"]["hasNextPage"]:
            return out
        after = page["pageInfo"]["endCursor"]


def fetch_domain_map():
    """The domains from the issue titled exactly "Domain map", or [] if there is none yet."""
    found = gh_json("issue", "list", "-R", f"{OWNER}/{REPO}", "--state", "all", "--search",
                    f'in:title "{DOMAIN_MAP_TITLE}"', "--json", "number,title,body")
    return next((domain_map(i["body"]) for i in found if i["title"].strip() == DOMAIN_MAP_TITLE), [])


def queue_of(open_items):
    """The ranked queue, the upstream reports and the issues in Handoff or Float, from the project's
    open items in rank order. A log is in none of them, and nor is a layer: a sub-issue of an open
    issue that isn't an epic, shown under its parent. A sub-issue of an epic is a task, and is in the
    queue. Handoff and Float issues stay out of the queue and the forecast."""
    by_number = {i["number"]: i for i in open_items}
    upstream = {name: [] for name in UPSTREAM.values()}
    queue, parked = [], []
    for item in open_items:
        which = upstream_of(item, item["labels"])
        parent = by_number.get(item["parent"])
        row = {"queue": schedule.queue_state(item["status"]), "labels": item["labels"]}
        waits = schedule.parked(row) or ("float" if schedule.floating(row) else None)
        if which:
            upstream[which].append({"number": item["number"], "title": item["title"], "url": item["url"]})
        elif waits:
            parked.append({"number": item["number"], "title": item["title"], "url": item["url"], "parked": waits})
        elif is_log(item) or (parent and not is_epic(parent)):
            continue  # a log, or a layer shown under its parent
        else:
            queue.append(item)
    return queue, upstream, parked


def handoff_view(issues, stacks, today):
    """The console's Handoff panel: the stacks of PRs in Handoff or Float (`schedule.stacks_of`, each PR
    with its `parked`), the issues (`queue_of`'s third list), and `counts`: the PRs and issues in
    Handoff and in Float, kept apart (Handoff is mergeable by the agent, Float never; FLOW.md). A PR in
    a stack only as the base of a parked one counts in neither."""
    def age(t):
        return max(0, (today - datetime.date.fromisoformat(t[:10])).days) if t else None

    counts = {k: {"prs": 0, "issues": 0} for k in ("handoff", "float")}
    for st in stacks:
        for p in st["prs"]:
            if p.get("parked") in counts:
                counts[p["parked"]]["prs"] += 1
    for i in issues:
        if i.get("parked") in counts:
            counts[i["parked"]]["issues"] += 1
    return {"counts": counts, "stacks": [{"base": st["base"], "main": st["main"], "prs": [
                {"number": p["number"], "title": p["title"], "url": p["url"], "author": p.get("author"),
                 "mergeable": p.get("mergeable"), "parked": p.get("parked"), "age": age(p.get("created")),
                 "base": p.get("base"), "head": p.get("head")} for p in st["prs"]]} for st in stacks],
            "issues": issues}


def build(today=None):
    today = today or datetime.date.today()
    proj = schedule.project()
    every = project_items(proj)
    open_items = [i for i in every if i["open"]]
    queue, upstream, parked_issues = queue_of(open_items)
    since = (today - datetime.timedelta(days=RATE_DAYS)).isoformat()
    closed = gh_json("issue", "list", "-R", f"{OWNER}/{REPO}", "--state", "closed", "--limit", "3000",
                     "--search", f"closed:>={since}", "--json", "number,createdAt,closedAt,stateReason,labels,issueType")
    closed_dates = [datetime.date.fromisoformat(c["closedAt"][:10]) for c in closed if queued_work(c)]
    rate = close_rate(closed_dates, today)
    hist = forecast(queue, [d["closed"] for d in rate["days"]], today)
    for i in queue:
        i["state"] = state_of(i)
    band = bands([(i["number"], i["state"]) for i in queue])
    prs = gh_json("pr", "list", "-R", f"{OWNER}/{REPO}", "--state", "merged", "--limit", "3000",
                  "--json", "number,title,body,url,mergedAt")
    doms = domains(fetch_domain_map(), repo_issues(), prs, band,
                   {i["number"]: {"queue": i["queue"], "eta": i["eta"]} for i in queue})
    log = gh_json("issue", "view", str(PLAN_LOG), "-R", f"{OWNER}/{REPO}", "--json", "comments")
    repo_open = schedule.repo_open_issues()
    project_prs = schedule.project_prs(proj)
    found = schedule.audit(schedule.items(proj), repo_open, datetime.datetime.now(datetime.timezone.utc),
                           prs=project_prs, main_at=schedule.main_moved_at())
    waiting = schedule.parked_work([], project_prs, schedule.open_prs())
    milestones = [{"title": m["title"], "open": m["open_issues"], "closed": m["closed_issues"], "due": m.get("due_on"),
                   "description": (m.get("description") or "")[:300]}
                  for m in gh_json("api", f"repos/{OWNER}/{REPO}/milestones?state=all&per_page=100")]
    return {
        "generated": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="minutes"),
        "today": today.isoformat(),
        "rate": rate,
        "estimate": {**hist, "trials": TRIALS, "seed": SEED, "percentiles": list(PERCENTILES),
                     "window": RATE_DAYS, "horizon": HORIZON_DAYS, "min_days": MIN_HISTORY_DAYS,
                     "min_units": MIN_HISTORY_UNITS},
        "steps": plan_steps(log["comments"]),
        "queue": [{
            "number": i["number"], "title": i["title"], "url": i["url"], "kind": i["kind"],
            "milestone": i["milestone"], "state": i["state"], "band": band[i["number"]], "blockers": i["blockers"],
            "labels": [l for l in i["labels"] if l in SHOWN_LABELS],
            "layers": i["layers"], "queue": i["queue"], "eta": i["eta"]} for i in queue],
        "upstream": upstream,
        "handoff": handoff_view(parked_issues, waiting["stacks"], today),
        "domains": doms,
        "milestones": milestone_etas(sorted(milestones, key=lambda m: (m["title"][0], int(re.sub(r"\D", "", m["title"].split()[0]) or 0))),
                                     queue, hist),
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
          f"{len(data['steps'])} plan steps, rate {data['rate']['low']}-{data['rate']['high']}/week, "
          f"ETAs from {data['estimate']['days']} days of history"
          f"{'' if data['estimate']['enough'] else ' (not enough history)'}")


if __name__ == "__main__":
    main()
