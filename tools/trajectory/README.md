# The trajectory console

The page of the trajectory console (#1327): https://claude.ai/artifact/8M5YoTCGB9cj1wm864z7KA. It
opens on a compact strip (the milestones' ETAs and figure tiles) above the domain bars, and has no
prose beyond one folded note on the forecast: other explanations are in hover titles. Time is in
days: the pace is closed a day, and every ETA is days from the build, with its date in the hover
title. It shows Verne's ranked queue as Now, Next and Later, each open milestone's ETA inside its
estimation margin, milestones, pace, plan steps, schedule health, parked upstream reports, and the
Handoff and Float items ([FLOW.md](../../FLOW.md#handoff)), PRs grouped by stack, with a chip for
each; neither is in the estimate. Handoff and Float are always counted apart (tiles, the panel's
counts, each stack's summary): Handoff is mergeable by the agent once triaged, Float is never merged.

## Milestone finish days

The top graph has one row per open milestone with a forecast, in order of its day: a dot at the day
it finishes at the measured room, inside a band over the interquartile range of the last week's days,
cyan for feature milestones (M) and pink for tooling ones (T). Each row is
labelled at its band with the milestone's short name (`short_name`: the title after its code, as
"Parametric types" for "M9 Parametric types"; cut at a dash, colon or comma past five words; else the
description's first clause; else the code), as is every list of milestones on the page; the code,
the days and the dates are in the hover, read against the time axis. `trajectory.py` recomputes it
on every build, from `schedule.py`'s own code, so the console and the project's Day iterations agree:

- **The room** is `schedule.capacity`'s: two budgets a day, measured over the last 3 days, the
  agent-hours closed (each closed task's `Actual (h)`, or the median actuals where it has none) and
  the layers merged (PRs). Before any actuals are recorded, it is the issues closed a day.
- **The packing** is `schedule.derive`'s: tasks in rank order, after their blockers, each into the
  first day with room in both budgets, costing its `Estimate (h)` and `Layers`, or the median actuals
  while it has none. Epics take no room. A milestone finishes on its last open issue's day.
- **The cone** (`budget_forecast`) runs that packing three times: at the measured room (the dot), and
  at the room times the third and the first quartile of the last 7 days' agent-hours over their
  median (`spread_of`; the band's ends): the interquartile range, the likely range rather than the
  worst day, while the actuals fill in.
- **Planned**: each milestone also shows the last Day iteration the project gives it, as the last
  `schedule.py sync --apply` placed it.
- **No forecast**: a milestone with no open issues is *done*; one whose open issues are none of them
  ranked in the queue is *not ranked*.

The queue's rows show each item's Day iteration and its estimates in the hover. Now is today's day
iteration (and earlier ones), with everything claimed, in review or waiting on a decision; Next is
tomorrow's; Later the rest, the day after tomorrow's counting as Soon (`bands_by_day`). A tile shows
the estimate coverage: how many open tasks carry an `Estimate (h)` (and `Layers`, in its hover).
`trajectory.json`'s `estimate` holds the room, the medians, the last 7 days, the cone's factors, the
coverage and the scale, which the page's note reads.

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
| Scheduled | Open chunks in Now, Next or Soon: today's, tomorrow's and the next day's iterations (and claimed work), from `trajectory.py`'s `bands_by_day()`, which the queue's columns read too |
| Pending | Every other open chunk |
| Unplanned | What the expected size leaves; a volt mark shows the expected size where the plan runs past it |

It reads a `trajectory.json` beside it. `tools/python/trajectory.py` builds that file from the issues
and the schedule project. Nothing in it is stored in the repository ([docs/PLANNING.md](../../docs/PLANNING.md)).

At a plan step, and only then:

    python3 tools/python/trajectory.py build/trajectory/trajectory.json

Then republish the console with two files: this `index.html`, and that `trajectory.json`.
