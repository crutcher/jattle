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

The order is a rough plan of what comes next, separate from dependencies, which stay GitHub's
"blocked by" links. Its truth is the project's manual order, which the maintainer changes by
dragging items in the project's table. The Rank field (a number, lower first, spaced by 10) mirrors
it, so that other views and tools can sort by it. Dragging doesn't change Rank: `sync` brings it back
into step, changing as few ranks as it can. `list` and `json` read the dragged order, so they are
right even before a sync.

The Iteration field (two-week iterations) is derived from the order too, by `derive`: rescheduling is
dragging, and the iterations follow on the next sync. Tasks are walked in order, and each takes the
earliest iteration that has room (`--per-iteration`) and is later than those of its open blockers. An
epic (labelled `epic`) takes no room: it goes in the iteration of its milestone's last open task, or,
if its milestone has none, the first one after its blockers. A blocker outside the project, or closed,
is ignored; one later in the order can't push an issue back, so the issue lands before its blocker
and `sync` names it. When the issues need more iterations than the field has, `sync` adds them, two
weeks each, keeping the existing ones' ids. It writes an issue's iteration only when it changes.

The Kind field (a single select: Feature, Meta or Introspection) says which share of the
introspection:meta:feature budget an issue's work counts in (docs/META_CYCLE.md). The audits read it, and
`next --kind K` picks for a kind that is under its share.

The project, its fields and its items are looked up at run time by the project's title and owner.
"""
import argparse, datetime, json, re, subprocess, sys, time

OWNER = "crutcher"
REPO = "verne"
TITLE = "Verne schedule"
RANK, ITERATION, KIND = "Rank", "Iteration", "Kind"
KINDS = ("Feature", "Meta", "Introspection")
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


def project():
    """The project's id, the ids of its Rank, Iteration and Kind fields, the Iteration field's
    iterations, and the Kind field's options by name."""
    found = find_project()
    if not found:
        sys.exit(f"schedule.py: no project titled {TITLE!r} for {OWNER}")
    fields = found["fields"]
    iteration = fields.get(ITERATION)
    kind = fields.get(KIND)
    return {"id": found["id"], "rank": fields[RANK]["id"], "iteration": iteration and iteration["id"],
            "iterations": iterations_of((iteration or {}).get("configuration") or {}),
            "kind": kind and kind["id"], "kinds": {o["name"]: o["id"] for o in (kind or {}).get("options") or []}}


def check():
    """The external names this tool looks up, resolved (spill 041: a rename changed `TITLE` while the
    project kept its old one): the repository, the project by its title, and its Rank and Iteration
    fields, and the Kind field's options. Gives the names that don't resolve; raises `OSError` if GitHub
    can't be asked."""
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
    missing += [f"field {name!r} of project {TITLE!r}" for name in (RANK, ITERATION, KIND) if name not in fields]
    if KIND in fields:
        options = {o["name"] for o in fields[KIND].get("options") or []}
        missing += [f"option {k!r} of field {KIND!r}" for k in KINDS if k not in options]
    return missing


def items(proj):
    """Every issue in the project, in its manual (dragged) order, with what `derive` needs: its
    milestone, whether it is an epic, and the open issues of this repository that it is blocked by."""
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
              content { ... on Issue { number title state url milestone { title }
                labels(first: 50) { nodes { name } }
                blockedBy(first: 100) { nodes { number state repository { nameWithOwner } } } } } } } } } }"""
                       % (RANK, ITERATION, KIND), id=proj["id"], **({"after": after} if after else {}))
        page = data["node"]["items"]
        for node in page["nodes"]:
            issue = node.get("content") or {}
            if "number" not in issue:
                continue  # a draft or a pull request
            rank = (node.get("rank") or {}).get("number")
            iteration = node.get("iteration") or {}
            out.append({"item": node["id"], "number": issue["number"], "title": issue["title"],
                        "state": issue["state"], "url": issue["url"],
                        "rank": None if rank is None else int(rank) if rank == int(rank) else rank,
                        "iteration": iteration.get("title"), "iteration_id": iteration.get("iterationId"),
                        "iteration_start": iteration.get("startDate"),
                        "kind": (node.get("kind") or {}).get("name"),
                        "milestone": (issue.get("milestone") or {}).get("title"),
                        "epic": any(l["name"] == "epic" for l in (issue.get("labels") or {}).get("nodes", [])),
                        "blockers": sorted(b["number"] for b in (issue.get("blockedBy") or {}).get("nodes", [])
                                           if b["state"] == "OPEN"
                                           and b["repository"]["nameWithOwner"] == f"{OWNER}/{REPO}")})
        if not page["pageInfo"]["hasNextPage"]:
            return out
        after = page["pageInfo"]["endCursor"]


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


def next_item(rows, kind=None):
    """The first open issue in schedule order that can start, its blockers closed and not an epic, of
    `kind` if given (META_CYCLE's Pick: a kind under its share takes its first item); or None."""
    for r in rows:
        if r["state"] == "OPEN" and not r["epic"] and not r["blockers"] and (kind is None or r.get("kind") == kind):
            return r
    return None


def move(proj, number, after, per=PER_ITERATION):
    rows = items(proj)
    row = find(rows, number)
    place_after(proj, row["item"], find(rows, after)["item"] if after else None)
    return sync(proj, unset={number}, per=per)


def show(rows):
    for r in rows:
        rank = "-" if r["rank"] is None else r["rank"]
        kind = f"  ({r['kind']})" if r.get("kind") else ""
        print(f"{rank:>6}  #{r['number']:<5} {r['title']}" + (f"  [{r['iteration']}]" if r["iteration"] else "") + kind)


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


def audit(rows, repo_open, now, stale_hours=48):
    """What keeps the schedule from showing the work: a read-only check, for a planning step.

    `rows` are the project's open issues in schedule order (`scheduled`); `repo_open` the
    repository's open issues, each with its `number`, `labels` (names) and `updatedAt` (ISO 8601);
    `now` a datetime. Gives lists of issue numbers, and pairs for `conflicts`:
      missing    open issues of the repository that the project doesn't hold (`add` them);
      no_kind    project issues with no Kind;
      no_task    epics whose milestone has no open task in the project;
      conflicts  (issue, blocker) pairs placed out of order (`conflicts`);
      stale      issues labelled status:in-progress, untouched for `stale_hours`.
    """
    inside = {r["number"] for r in rows}
    milestones = {r["milestone"] for r in rows if not r["epic"] and r["milestone"]}
    old = now - datetime.timedelta(hours=stale_hours)

    def touched(i):
        return datetime.datetime.fromisoformat(i["updatedAt"].replace("Z", "+00:00"))

    return {
        "missing": sorted(i["number"] for i in repo_open if i["number"] not in inside),
        "no_kind": [r["number"] for r in rows if not r.get("kind")],
        "no_task": [r["number"] for r in rows if r["epic"] and r["milestone"] not in milestones],
        "conflicts": conflicts(rows, derive(rows)),
        "stale": sorted(i["number"] for i in repo_open
                        if "status:in-progress" in i["labels"] and touched(i) < old),
    }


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
               "stale": "status:in-progress, untouched for 48 hours"}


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
    nx = sub.add_parser("next")
    nx.add_argument("--kind", choices=KINDS)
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
    proj = project()
    if args.command == "list":
        show(scheduled(proj))
    elif args.command == "json":
        json.dump([{k: r[k] for k in ("place", "rank", "number", "title", "iteration", "iteration_start", "kind", "url")}
                   for r in scheduled(proj)], sys.stdout, indent=1)
        print()
    elif args.command == "audit":
        found = audit(scheduled(proj), repo_open_issues(), datetime.datetime.now(datetime.timezone.utc))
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
        row = next_item(scheduled(proj), args.kind)
        if row is None:
            print("nothing can start" + (f" of kind {args.kind}" if args.kind else ""))
            return 1
        show([row])
    elif args.command == "add":
        result = add(proj, args.number, args.per_iteration, args.kind)
        if result:
            report(proj, result, False)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "move":
        report(proj, move(proj, args.number, None if args.first else args.after, args.per_iteration), False)
        show([r for r in scheduled(proj) if r["number"] == args.number])


if __name__ == "__main__":
    sys.exit(main())
