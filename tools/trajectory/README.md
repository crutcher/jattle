# The trajectory console

The page of the trajectory console (#1327): https://claude.ai/artifact/8M5YoTCGB9cj1wm864z7KA. It
shows Verne's ranked queue as Now, Next and Later, with a forecast cone from the close rate,
milestones, pace, plan steps, schedule health and parked upstream reports.

It reads a `trajectory.json` beside it. `tools/python/trajectory.py` builds that file from the issues
and the schedule project. Nothing in it is stored in the repository ([docs/PLANNING.md](../../docs/PLANNING.md)).

At a plan step, and only then:

    python3 tools/python/trajectory.py build/trajectory/trajectory.json

Then republish the console with two files: this `index.html`, and that `trajectory.json`.
