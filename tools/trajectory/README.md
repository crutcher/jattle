# The trajectory console

The page of the trajectory console (#1327): https://claude.ai/artifact/8M5YoTCGB9cj1wm864z7KA. It
opens on a compact strip (the forecast cone and figure tiles) above the domain bars, and has no
prose: explanations are in hover titles. Time is in days: the pace is closed a day, and every ETA is
days from the build, with its date in the hover title. It shows Verne's ranked queue as Now, Next
and Later, with a forecast cone from the close rate,
milestones, pace, plan steps, schedule health, parked upstream reports, and the Handoff and Float
items ([FLOW.md](../../FLOW.md#handoff)), PRs grouped by stack, with a chip for each; neither is in
the forecast.

Its **Domains** section is the high-level view: one bar per domain (the Julia surface map, then the
tooling and utility domains), at the domain's expected size in layers, split into done, scheduled in
this work, pending and not yet planned. Each segment is a chunk, one planned stack (an issue); a
domain opens to its chunks grouped by area, and a chunk opens to its issue, its layer sub-issues and
its merged pull requests.

| Term | Where it comes from |
|---|---|
| Domain, its expected size | The issue titled `Domain map`: one fenced `domains` block, a JSON array of `{"id","name","group","expected","summary","basis"}`, set at plan steps |
| An issue's domain and areas | Its `domain:<id>` label and its `area:*` labels; with no domain label, or one not in the map, it shows under Unassigned |
| Chunk | An issue that is work: not a log, an upstream report or an epic, not closed as not planned, and not a layer (a sub-issue of a non-epic issue) |
| Done layers | Merged PRs whose title names the chunk or one of its layers as `#N`, or, with none in the title, whose body closes it or names it as "part of", "for" or "of"; at least the closed layers, and at least one for a closed chunk |
| Layers left | Its open layer sub-issues; with none, an estimate (striped): the domain's mean layers per closed chunk, less those done, at least one |
| Scheduled | Open chunks in Now, Next, or the two unblocked ranked items after Next (Soon), from `trajectory.py`'s `bands()`, which the queue's columns read too |
| Pending | Every other open chunk |
| Unplanned | What the expected size leaves; a volt mark shows the expected size where the plan runs past it |

It reads a `trajectory.json` beside it. `tools/python/trajectory.py` builds that file from the issues
and the schedule project. Nothing in it is stored in the repository ([docs/PLANNING.md](../../docs/PLANNING.md)).

At a plan step, and only then:

    python3 tools/python/trajectory.py build/trajectory/trajectory.json

Then republish the console with two files: this `index.html`, and that `trajectory.json`.
