# The trajectory console

The page of the trajectory console (#1327): https://claude.ai/artifact/8M5YoTCGB9cj1wm864z7KA. It
opens on a compact strip (the milestones' ETAs and figure tiles) above the domain bars, and has no
prose beyond one folded note on the ETA method: other explanations are in hover titles. Time is in
days: the pace is closed a day, and every ETA is days from the build, with its date in the hover
title. It shows Verne's ranked queue as Now, Next and Later, each open milestone's ETA inside its
estimation margin, milestones, pace, plan steps, schedule health, parked upstream reports, and the
Handoff and Float items ([FLOW.md](../../FLOW.md#handoff)), PRs grouped by stack, with a chip for
each; neither is in the estimate. Handoff and Float are always counted apart (tiles, the panel's
counts, each stack's summary): Handoff is mergeable by the agent once triaged, Float is never merged.

## Milestone ETAs (#1687)

The top graph has one row per open milestone with an estimate, in order of its median: a band from
its 10th to its 90th percentile completion day, a dot at the median, cyan for feature milestones
(M) and pink for tooling ones (T). Each row is labelled at its band with the milestone's short name
(`short_name`: the title after its code, as "Parametric types" for "M9 Parametric types"; cut at a
dash, colon or comma past five words; else the description's first clause; else the code), as is
every list of milestones on the page; the code, the days and the dates are in the hover, read
against the time axis. `trajectory.py` recomputes it on every build:

- **Work** is the issues completed each day that had waited at least a day, upstream reports and
  logs aside (`queued_work`), counted over the last 14 full days, or from the first such close if
  that is later (`close_rate`). Today is left out, since it isn't over.
- **What is left** is the ranked queue in rank order, an item with open layer sub-issues counting
  once per open layer (`units`). A milestone is done when its last ranked item is, so its ETA is
  that item's.
- **The estimate** (`simulate`) runs 2000 trials with a fixed seed (1), so a build is reproducible
  from its data. Each trial resamples the window's days with replacement (how fast the coming weeks
  might be, given what was seen), then draws each future day's throughput from that resample until
  the queue is done, or 730 days pass. The first draw carries the uncertainty of the rate itself, so
  the band narrows as the window fills with days that agree and widens when they vary; the second
  is the day-to-day noise.
- **The ETA** (`eta_of`) is the 10th, 50th and 90th percentile day (nearest rank). A 90th
  percentile past the horizon draws an open end.
- **No estimate**: a milestone with no open issues is *done*; one whose open issues are none of them
  ranked in the queue is *not ranked*; with fewer than 3 days or 5 issues in the window, every
  milestone says *not enough history* (`history_check`); one whose median trial runs past the horizon
  is *past the horizon*. These are named under the graph instead of drawn.

The queue's rows and the domain view's chunks show the same estimate per item: the median day, with
the 10th–90th percentile days in brackets. `trajectory.json`'s `estimate` holds the window's summary
(days, units, mean, standard deviation) and the parameters, which the page's note reads.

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
