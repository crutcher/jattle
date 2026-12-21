#!/usr/bin/env python3
"""The schedule order of Jattle's open issues, kept in the GitHub project "Jattle schedule".

  schedule.py list               the open issues in schedule order: rank, number, title, iteration
  schedule.py json               the same, as JSON
  schedule.py add N              adds issue N to the project, last in the order
  schedule.py move N --after M   moves issue N to just after issue M (--first: to the top)
  schedule.py sync               renumbers Rank to follow the order dragged in the project

The order is a rough plan of what comes next, separate from dependencies, which stay GitHub's
"blocked by" links. Its truth is the project's manual order, which the maintainer changes by
dragging items in the project's table. The Rank field (a number, lower first, spaced by 10) mirrors
it, so that other views and tools can sort by it. Dragging doesn't change Rank: `sync` brings it back
into step, changing as few ranks as it can. `list` and `json` read the dragged order, so they are
right even before a sync.

The project, its fields and its items are looked up at run time by the project's title and owner.
"""
import argparse, json, subprocess, sys

OWNER = "crutcher"
REPO = "jattle"
TITLE = "Jattle schedule"
RANK, ITERATION = "Rank", "Iteration"
STEP = 10


def graphql(query, **variables):
    """Runs a GraphQL query or mutation through `gh`. Tests replace this function."""
    args = ["gh", "api", "graphql", "-f", f"query={query}"]
    for name, value in variables.items():
        args += ["-F" if isinstance(value, int) else "-f", f"{name}={value}"]
    out = subprocess.run(args, capture_output=True, text=True)
    if out.returncode:
        sys.exit(f"schedule.py: gh api graphql failed: {out.stderr.strip() or out.stdout.strip()}")
    return json.loads(out.stdout)["data"]


def project():
    """The project's id and the ids of its Rank and Iteration fields."""
    data = graphql("""query($owner: String!, $title: String!) {
      user(login: $owner) { projectsV2(first: 20, query: $title) { nodes {
        id title fields(first: 50) { nodes { ... on ProjectV2FieldCommon { id name } } } } } } }""",
                   owner=OWNER, title=TITLE)
    found = [p for p in data["user"]["projectsV2"]["nodes"] if p["title"] == TITLE]
    if not found:
        sys.exit(f"schedule.py: no project titled {TITLE!r} for {OWNER}")
    fields = {f["name"]: f["id"] for f in found[0]["fields"]["nodes"] if f}
    return {"id": found[0]["id"], "rank": fields[RANK], "iteration": fields.get(ITERATION)}


def items(proj):
    """Every issue in the project, in its manual (dragged) order."""
    out, after = [], None
    while True:
        data = graphql("""query($id: ID!, $after: String) { node(id: $id) { ... on ProjectV2 {
          items(first: 100, after: $after, orderBy: {field: POSITION, direction: ASC}) {
            pageInfo { hasNextPage endCursor }
            nodes { id
              rank: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldNumberValue { number } }
              iteration: fieldValueByName(name: "%s") { ... on ProjectV2ItemFieldIterationValue { title } }
              content { ... on Issue { number title state url } } } } } } }""" % (RANK, ITERATION),
                       id=proj["id"], **({"after": after} if after else {}))
        page = data["node"]["items"]
        for node in page["nodes"]:
            issue = node.get("content") or {}
            if "number" not in issue:
                continue  # a draft or a pull request
            rank = (node.get("rank") or {}).get("number")
            out.append({"item": node["id"], "number": issue["number"], "title": issue["title"],
                        "state": issue["state"], "url": issue["url"],
                        "rank": None if rank is None else int(rank) if rank == int(rank) else rank,
                        "iteration": (node.get("iteration") or {}).get("title")})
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


def place_after(proj, item, after):
    graphql("""mutation($p: ID!, $i: ID!%s) { updateProjectV2ItemPosition(input:
      {projectId: $p, itemId: $i%s}) { clientMutationId } }""" % (
        (", $a: ID!", ", afterId: $a") if after else ("", "")),
            p=proj["id"], i=item, **({"a": after} if after else {}))


def sync(proj, unset=()):
    """Makes the open issues' ranks rise along the dragged order; `unset` are issues whose rank to
    disregard (one just moved). Returns the ranks it changed, as {number: rank}."""
    rows = scheduled(proj)
    changes = resequence([None if r["number"] in unset else r["rank"] for r in rows])
    for k, rank in changes.items():
        if rows[k]["rank"] != rank:
            set_rank(proj, rows[k]["item"], rank)
    return {rows[k]["number"]: rank for k, rank in changes.items() if rows[k]["rank"] != rank}


def find(rows, number):
    for row in rows:
        if row["number"] == number:
            return row
    sys.exit(f"schedule.py: #{number} isn't in the project (schedule.py add {number})")


def add(proj, number):
    rows = items(proj)
    if any(r["number"] == number for r in rows):
        print(f"#{number} is already in the project")
        return
    issue = graphql("""query($o: String!, $r: String!, $n: Int!) { repository(owner: $o, name: $r) {
      issue(number: $n) { id } } }""", o=OWNER, r=REPO, n=number)["repository"]["issue"]
    item = graphql("""mutation($p: ID!, $c: ID!) { addProjectV2ItemById(input: {projectId: $p, contentId: $c})
      { item { id } } }""", p=proj["id"], c=issue["id"])["addProjectV2ItemById"]["item"]["id"]
    if rows:
        place_after(proj, item, rows[-1]["item"])
    sync(proj, unset={number})


def move(proj, number, after):
    rows = items(proj)
    row = find(rows, number)
    place_after(proj, row["item"], find(rows, after)["item"] if after else None)
    sync(proj, unset={number})


def show(rows):
    for r in rows:
        rank = "-" if r["rank"] is None else r["rank"]
        print(f"{rank:>6}  #{r['number']:<5} {r['title']}" + (f"  [{r['iteration']}]" if r["iteration"] else ""))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list")
    sub.add_parser("json")
    sub.add_parser("sync")
    a = sub.add_parser("add")
    a.add_argument("number", type=int)
    m = sub.add_parser("move")
    m.add_argument("number", type=int)
    where = m.add_mutually_exclusive_group(required=True)
    where.add_argument("--after", type=int)
    where.add_argument("--first", action="store_true")
    args = parser.parse_args(argv)
    proj = project()
    if args.command == "list":
        show(scheduled(proj))
    elif args.command == "json":
        json.dump([{k: r[k] for k in ("place", "rank", "number", "title", "iteration", "url")}
                   for r in scheduled(proj)], sys.stdout, indent=1)
        print()
    elif args.command == "sync":
        for number, rank in sync(proj).items():
            print(f"#{number}: rank {rank}")
    elif args.command == "add":
        add(proj, args.number)
        show([r for r in scheduled(proj) if r["number"] == args.number])
    elif args.command == "move":
        move(proj, args.number, None if args.first else args.after)
        show([r for r in scheduled(proj) if r["number"] == args.number])


if __name__ == "__main__":
    main()
