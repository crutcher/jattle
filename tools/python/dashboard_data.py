#!/usr/bin/env python3
"""Writes the progress dashboard's data files from GitHub and the local toolchain state.

  dashboard_data.py OUT_DIR
"""
import json, os, re, subprocess, sys

REPO = "crutcher/verne"
RATTLE = os.path.expanduser("~/git/rattle")
out = sys.argv[1]

def gh(*args):
    return json.loads(subprocess.run(["gh", *args], capture_output=True, text=True, check=True).stdout)

issues = gh("issue", "list", "-R", REPO, "--state", "all", "--limit", "5000", "--json",
            "number,title,state,labels,milestone,url,closedAt,body,issueType")
prs = gh("pr", "list", "-R", REPO, "--state", "all", "--limit", "5000", "--json", "number,title,state,url,mergedAt")
milestones = gh("api", f"repos/{REPO}/milestones?state=all&per_page=100")
# `gh … list` stops at its --limit without saying so: a full list must stay below it.
for name, got in (("issues", issues), ("pull requests", prs)):
    if len(got) >= 5000:
        sys.exit(f"dashboard_data.py: {len(got)} {name}, at the --limit; raise it")
if len(milestones) >= 100:
    sys.exit("dashboard_data.py: 100 milestones, a full page; page through them")

def status(issue, labels):
    if issue["state"] == "CLOSED":
        return "Done"
    for name, word in (("status:blocked", "Blocked"), ("status:in-progress", "In progress"),
                       ("status:ready-for-review", "In review"), ("decision", "Needs your decision")):
        if name in labels:
            return word
    return "Planned"

# Each card's color says what kind of work it is. The first rule that fits decides.
def category(row, labels):
    code = row["milestone"].split()[0] if row["milestone"] != "None" else ""
    title = row["title"]
    if "bug" in labels or "upstream-julia" in labels:
        return "Bugs"
    if code in ("T1", "T3") or code == "M3" or "area:testing" in labels or "conformance" in labels:
        return "Testing"
    if code in ("T2", "T4"):
        return "Tooling"
    if code in ("T5", "M0") or "infra" in labels or "Horizon" in title:
        return "Infrastructure"
    if re.search(r"\b(Nat|BigInt|BigFloat|[Bb]ig numbers|numeric literals)\b", title):
        return "Numbers"
    if "area:syntax" in labels or code in ("M1", "M2") or "validate_tokens" in title:
        return "Syntax"
    return "Semantics"

# The schedule order (tools/python/schedule.py): each open issue's Rank in the "Verne schedule" project, lower
# first, and its Iteration (which `schedule.py sync` derives from the order), or None if it isn't in the
# project. Closed issues have none.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import schedule
project = schedule.project()
scheduled = {r["number"]: r for r in schedule.scheduled(project)}
ranks = {n: r["rank"] for n, r in scheduled.items()}

# The iterations, in order: the current one and those to come, after any that are over but still
# hold an open issue (as before a sync).
import datetime
held = {r["iteration"] for r in scheduled.values()}
iterations = []
for it in [i for i in project["iterations"]["completed"] if i["title"] in held] + project["iterations"]["active"]:
    start = datetime.date.fromisoformat(it["start"])
    end = start + datetime.timedelta(days=it["duration"] - 1)
    iterations.append({"order": len(iterations), "title": it["title"], "start": it["start"], "end": end.isoformat(),
                       "duration": it["duration"], "current": start <= datetime.date.today() <= end,
                       "open": sum(r["iteration"] == it["title"] for r in scheduled.values())})
json.dump(iterations, open(f"{out}/iterations.json", "w"), indent=0)

def iteration_of(number):
    r = scheduled.get(number) or {}
    return {"iteration": r.get("iteration"), "iteration_start": r.get("iteration_start")}

rows = []
for issue in sorted(issues, key=lambda i: i["number"]):
    labels = [l["name"] for l in issue["labels"]]
    row = {
        "number": issue["number"], "title": issue["title"],
        "milestone": (issue["milestone"] or {}).get("title", "None"),
        "status": status(issue, labels), "kind": "Epic" if "epic" in labels else "Task",
        "decision": "decision" in labels, "url": issue["url"], "rank": ranks.get(issue["number"]),
        **iteration_of(issue["number"]),
    }
    row["category"] = category(row, labels)
    rows.append(row)
json.dump(rows, open(f"{out}/issues.json", "w"), indent=0)

def order(title):
    m = re.match(r"([MST])(\d+)", title)
    return "MTS".index(m.group(1)) * 100 + int(m.group(2))

# A count of tasks for each status that status() gives, under these keys. "not_started" counts the
# Planned status alone; a milestone's older "planned" also counts the tasks that wait on a decision.
STATUS_KEYS = (("Done", "done"), ("In progress", "in_progress"), ("In review", "in_review"),
               ("Blocked", "blocked"), ("Needs your decision", "decision"), ("Planned", "not_started"))

def by_status(tasks):
    return {key: sum(r["status"] == word for r in tasks) for word, key in STATUS_KEYS}

ms = []
areas = []
for m in sorted(milestones, key=lambda m: order(m["title"])):
    tasks = [r for r in rows if r["milestone"] == m["title"] and r["kind"] == "Task"]
    done = sum(r["status"] == "Done" for r in tasks)
    active = sum(r["status"] in ("In progress", "In review", "Blocked") for r in tasks)
    code = m["title"].split()[0]
    ms.append({
        "order": order(m["title"]), "milestone": m["title"], "code": code,
        "name": m["title"].split(" ", 1)[1], "about": m["description"],
        "tasks": len(tasks), "done": done, "active": active, "planned": len(tasks) - done - active,
        "split": len(tasks) > 0, "track": "Tooling" if m["title"].startswith("T") else "Feature",
        "phase": "Done" if tasks and done == len(tasks) else "Active" if done or active else "Ahead",
        **by_status(tasks),
    })
    # The milestone's tasks by work area (each issue's category), largest first.
    for area in sorted({r["category"] for r in tasks}, key=lambda a: (-sum(r["category"] == a for r in tasks), a)):
        mine = [r for r in tasks if r["category"] == area]
        areas.append({"key": f"{code}/{area}", "milestone": m["title"], "code": code, "area": area,
                      "tasks": len(mine), **by_status(mine)})
json.dump(ms, open(f"{out}/milestones.json", "w"), indent=0)
json.dump(areas, open(f"{out}/areas.json", "w"), indent=0)

# The graph of open work: each open issue with its progress, and the open issues it waits on (GitHub's
# "blocked by" links). Progress is an issue's checklist if it has one; or else, for an epic, the share of
# its milestone's tasks that are done; or else 0. A log (issue type Log, such as the state issue #39)
# isn't work, so it is left out. (The `handoff` label once marked #39; it now means FLOW.md's Handoff.)
by_number = {r["number"]: r for r in rows}

# A card's name: a few words. Rules give most; these read better said by hand.
SHORT = {
    5: "Conformance harness", 21: "Parser losslessness", 22: "Parser conformance", 42: "Grapheme clusters",
    27: "Heap and arrays", 30: "Modules and the CLI", 43: "Bidi formatting", 44: "Julia test library", 45: "Upstream: overlong UTF-8", 47: "Upstream: ' after string",
    49: "Matcher trait", 50: "Matcher combinators", 51: "Container matchers", 52: "Option/Result matchers",
    53: "Lexer tests → matchers", 54: "Parser tests → matchers", 69: "Integer literal values", 70: "String escapes",
    73: "Identifier normalization", 92: "validate_tokens", 95: "Literal values", 96: "BigInt", 97: "BigFloat",
    99: "Big numbers", 100: "Differential fuzzing", 101: "Horizon", 105: "Property testing", 108: "Depth exhaustion",
    109: "Leaves vs tokens", 110: "Float literal bugs", 117: "Mutation testing", 118: "Shared limb lemmas",
    119: "Fuzz lexer & parser", 120: "Julia test files", 121: "Benchmarks", 122: "Faster Nat", 123: "Tracker graph",
}

def short_name(number, title):
    if number in SHORT:
        return SHORT[number]
    m = re.match(r"[MT]\d+: (.*)", title)
    if m:  # an epic: its milestone's name
        title = m.group(1)
    head = title.split(":", 1)[0] if ":" in title and len(title.split(":", 1)[0].split()) <= 3 else title
    head = re.sub(r"\s*\(.*?\)", "", head).split(",")[0]
    words = head.split()
    return " ".join(words[:4]) + ("…" if len(words) > 4 else "")

def summary(body):
    """The first paragraph of an issue's text, as plain words."""
    for para in re.split(r"\n\s*\n", body or ""):
        para = para.strip()
        if not para or para.startswith(("#", "- [", "* [", "|", "```", "<!--")):
            continue
        # Lines that only point elsewhere ("Part of #37. Depends on #49.") say nothing on their own.
        bare = re.sub(r"#\d+|[^A-Za-z ]", " ", para)
        if len(para) < 90 and re.match(r"(Part of|Split (from|out of)|Related|related|Restated in|See the claims|Depends on|Stage [AB])", para):
            continue
        if len(bare.split()) < 4:
            continue
        text = re.sub(r"<[^>]+>", " ", para)
        text = re.sub(r"^\s*[-*] ", "", text, flags=re.M)
        text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
        text = text.replace("`", "").replace("**", "")
        text = " ".join(text.split())
        return text if len(text) <= 420 else text[:419].rsplit(" ", 1)[0] + "…"
    return ""
milestone_share = {m["milestone"]: (m["done"], m["tasks"]) for m in ms}
graph = []
for issue in sorted(issues, key=lambda i: i["number"]):
    if issue["state"] != "OPEN" or (issue.get("issueType") or {}).get("name") == "Log" or issue["number"] == 39:
        continue
    row = by_number[issue["number"]]
    body = issue.get("body") or ""
    boxes = re.findall(r"^\s*[-*] \[([ xX])\]", body, re.M)
    if boxes:
        done, total = sum(b != " " for b in boxes), len(boxes)
    elif row["kind"] == "Epic":
        done, total = milestone_share.get(row["milestone"], (0, 0))
    else:
        done, total = 0, 0
    blockers = gh("api", f"repos/{REPO}/issues/{issue['number']}/dependencies/blocked_by")
    waits = sorted(b["number"] for b in blockers if b["state"] == "open" and b["number"] in by_number)
    code = row["milestone"].split()[0] if row["milestone"] != "None" else ""
    graph.append({
        "number": row["number"], "short": short_name(row["number"], row["title"]), "title": row["title"],
        "summary": (next((m["about"] for m in ms if m["milestone"] == row["milestone"]), "") if row["kind"] == "Epic" and code
                    else "") or summary(body), "category": row["category"], "url": row["url"], "milestone": row["milestone"], "code": code,
        "track": "Tooling" if code.startswith("T") else "Feature", "kind": row["kind"], "status": row["status"],
        "done": done, "total": total, "percent": round(100 * done / total) if total else 0,
        "waits_on": " ".join(str(n) for n in waits), "rank": row["rank"],
        "iteration": row["iteration"], "iteration_start": row["iteration_start"],
    })
open_numbers = {g["number"] for g in graph}
for g in graph:
    g["waits_on"] = " ".join(n for n in g["waits_on"].split() if int(n) in open_numbers)

# An issue's depth is the longest chain of open "blocked by" links before it: 0 for what can start
# now, and one more than its deepest blocker otherwise. A link that closes a loop counts for nothing.
by_open = {g["number"]: g for g in graph}
depths = {}
def depth(number, visiting=frozenset()):
    if number in depths:
        return depths[number]
    if number in visiting:
        return -1
    waits = [int(n) for n in by_open[number]["waits_on"].split()]
    depths[number] = d = max((depth(w, visiting | {number}) + 1 for w in waits), default=0)
    return d
for g in graph:
    g["depth"] = depth(g["number"])
json.dump(graph, open(f"{out}/graph.json", "w"), indent=0)

# The toolchain: how far Rattle's bootstrap has got, and how long it may take yet.
import datetime, glob, time

def mtimes(pattern):
    return [os.path.getmtime(f) for f in glob.glob(pattern)]

def bootstrap():
    """The bootstrap's state, with a range of hours left.

    Only stage 1 says in its log which phase it is in, and none of its phases counts its progress in
    a way that gives a rate. So each phase has a range of minutes, a guess from Rattle's figures (a
    whole bootstrap takes four to six hours on 12 cores, stage 1 about two of them) and from what
    this machine has done so far. Stages 2 to 5 share Rattle's two to four hours, by a guess at
    each one's part, less the time that the current one has run.
    """
    root = f"{RATTLE}/rattle/build"
    log = open(f"{RATTLE}/bootstrap.log", errors="replace").read() if os.path.exists(f"{RATTLE}/bootstrap.log") else ""
    stages = [int(n) for n in re.findall(r"^Stage (\d)", log, re.M)]
    stage = stages[-1] if stages else 0
    now = time.time()
    if os.path.exists(f"{root}/rattle"):
        return {"state": "Built", "stage": 5, "remaining": "none", "eta": "", "elapsed": "",
                "basis": "The compiler is built."}
    pids = subprocess.run(["pgrep", "-f", "bootstrap.sh"], capture_output=True, text=True).stdout.split()
    if not pids:
        return {"state": "Stopped", "stage": stage, "remaining": "unknown", "eta": "", "elapsed": "",
                "basis": "The bootstrap isn't running and the compiler isn't built, so it has to be started again."}
    age = max(int(subprocess.run(["ps", "-o", "etimes=", "-p", pid], capture_output=True, text=True).stdout or 0)
              for pid in pids)
    later = {2: (0.9, 1.8), 3: (0.4, 0.8), 4: (0.35, 0.7), 5: (0.35, 0.7)}  # hours, adding up to 2 to 4
    def after(n):
        return tuple(sum(later[m][i] for m in range(n + 1, 6)) for i in (0, 1))
    if stage <= 1:
        if "survey:" in log:
            phase, here = "running its backend", (0.15, 1.0)
        elif re.search(r"^MIR: \d+ batches", log, re.M):
            phase, here = "finishing its front end", (0.3, 1.25)
        elif "names:" in log:
            phase, here = "resolving names", (0.75, 1.75)
        elif "Stage 1" in log:
            phase, here = "parsing", (1.0, 2.0)
        else:
            phase, here = "building AnTT", (1.25, 2.25)
        low, high = here[0] + sum(later[m][0] for m in range(2, 6)), here[1] + sum(later[m][1] for m in range(2, 6))
        state = f"Stage 1 of 5, {phase}"
        basis = (f"Stage 1 is {phase}, guessed at {here[0] * 60:.0f} to {here[1] * 60:.0f} more minutes. "
                 "Stages 2 to 5 follow, which Rattle's figures put at two to four hours together.")
    else:
        started = min([os.path.getmtime(f) for f in glob.glob(f"{root}/stage{stage}/*")] or [now])
        ran = (now - started) / 3600
        low = max(later[stage][0] - ran, 0.05) + after(stage)[0]
        high = max(later[stage][1] - ran, 0.25) + after(stage)[1]
        state = f"Stage {stage} of 5"
        basis = (f"Stage {stage} began {ran * 60:.0f} minutes ago, and doesn't report its progress. This splits Rattle's "
                 "figure of two to four hours for stages 2 to 5 by a guess at each one's part.")
    fmt = lambda h: f"{h * 60:.0f} minutes" if h < 1 else f"{h:.1f} hours"
    clock = lambda h: datetime.datetime.fromtimestamp(now + h * 3600).strftime("%H:%M")
    return {"state": state, "stage": stage, "remaining": f"{fmt(low)} to {fmt(high)}",
            "eta": f"{clock(low)} to {clock(high)} {time.strftime('%Z')}", "elapsed": fmt(age / 3600), "basis": basis}

boot = bootstrap()
toolchain = "Built" if boot["state"] == "Built" else boot["state"]
facts = [
    {"key": "toolchain", "label": "Rattle compiler", "value": toolchain,
     "detail": "Bootstrapped from source at the pinned commit. Nothing in Rattle can be built or proved until it is done."},
    {"key": "boot_remaining", "label": "Time left", "value": boot["remaining"], "detail": boot["basis"]},
    {"key": "boot_eta", "label": "Expected done", "value": boot["eta"], "detail": ""},
    {"key": "boot_elapsed", "label": "Running for", "value": boot.get("elapsed", ""), "detail": ""},
    {"key": "boot_basis", "label": "How this is estimated", "value": boot["basis"], "detail": ""},
    {"key": "refreshed", "label": "Refreshed", "value": time.strftime("%H:%M %Z"), "detail": ""},
    {"key": "merged", "label": "Pull requests merged", "value": str(sum(p["state"] == "MERGED" for p in prs)),
     "detail": "Into main."},
    {"key": "open_prs", "label": "Pull requests open", "value": str(sum(p["state"] == "OPEN" for p in prs)), "detail": ""},
]
json.dump(facts, open(f"{out}/facts.json", "w"), indent=0)
print(json.dumps(boot, indent=1)); print(toolchain, len(rows), "issues", len(ms), "milestones", len(graph), "open in the graph")
