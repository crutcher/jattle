#!/usr/bin/env python3
"""Writes the progress dashboard's data files from GitHub and the local toolchain state.

  dashboard_data.py OUT_DIR
"""
import json, os, re, subprocess, sys

REPO = "crutcher/jattle"
RATTLE = os.path.expanduser("~/git/rattle")
out = sys.argv[1]

def gh(*args):
    return json.loads(subprocess.run(["gh", *args], capture_output=True, text=True, check=True).stdout)

issues = gh("issue", "list", "-R", REPO, "--state", "all", "--limit", "500", "--json",
            "number,title,state,labels,milestone,url,closedAt")
prs = gh("pr", "list", "-R", REPO, "--state", "all", "--limit", "500", "--json", "number,title,state,url,mergedAt")
milestones = gh("api", f"repos/{REPO}/milestones?state=all&per_page=100")

def status(issue, labels):
    if issue["state"] == "CLOSED":
        return "Done"
    for name, word in (("status:blocked", "Blocked"), ("status:in-progress", "In progress"),
                       ("status:ready-for-review", "In review"), ("decision", "Needs your decision")):
        if name in labels:
            return word
    return "Planned"

rows = []
for issue in sorted(issues, key=lambda i: i["number"]):
    labels = [l["name"] for l in issue["labels"]]
    rows.append({
        "number": issue["number"], "title": issue["title"],
        "milestone": (issue["milestone"] or {}).get("title", "None"),
        "status": status(issue, labels), "kind": "Epic" if "epic" in labels else "Task",
        "decision": "decision" in labels, "url": issue["url"],
    })
json.dump(rows, open(f"{out}/issues.json", "w"), indent=0)

def order(title):
    m = re.match(r"([MST])(\d+)", title)
    return "MTS".index(m.group(1)) * 100 + int(m.group(2))

ms = []
for m in sorted(milestones, key=lambda m: order(m["title"])):
    tasks = [r for r in rows if r["milestone"] == m["title"] and r["kind"] == "Task"]
    done = sum(r["status"] == "Done" for r in tasks)
    active = sum(r["status"] in ("In progress", "In review", "Blocked") for r in tasks)
    ms.append({
        "order": order(m["title"]), "milestone": m["title"], "code": m["title"].split()[0],
        "name": m["title"].split(" ", 1)[1], "about": m["description"],
        "tasks": len(tasks), "done": done, "active": active, "planned": len(tasks) - done - active,
        "split": len(tasks) > 0,
        "phase": "Done" if tasks and done == len(tasks) else "Active" if done or active else "Ahead",
    })
json.dump(ms, open(f"{out}/milestones.json", "w"), indent=0)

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
print(json.dumps(boot, indent=1)); print(toolchain, len(rows), "issues", len(ms), "milestones")
