"""Tests for trajectory.py's pure parts: the close rate, what counts toward it, the ETA estimate and the
milestones' ETAs, the planning log's steps, the queue state, the bands and the domain view."""

import datetime
import unittest

import trajectory

D = datetime.date


def item(number, layers=(), labels=(), status=None, blockers=()):
    return {"number": number, "layers": [{"done": d} for d in layers], "labels": list(labels), "status": status,
            "blockers": list(blockers)}


class CloseRate(unittest.TestCase):
    def test_days_from_the_first_close(self):
        closed = [D(2026, 12, 20)] * 2 + [D(2026, 12, 21)] * 8 + [D(2026, 12, 22)] * 11 + [D(2026, 12, 23)] * 2
        rate = trajectory.close_rate(closed, D(2026, 12, 24))
        self.assertEqual([d["closed"] for d in rate["days"]], [2, 8, 11, 2])
        self.assertEqual(rate["days"][0]["date"], "2026-12-20")
        self.assertEqual(rate["mid"], 35)
        self.assertEqual((rate["low"], rate["high"]), (14.0, 61.2))
        self.assertEqual(rate["day"], {"mid": 5.0, "low": 2.0, "high": 8.8})

    def test_today_is_left_out(self):
        rate = trajectory.close_rate([D(2026, 12, 23), D(2026, 12, 24)], D(2026, 12, 24))
        self.assertEqual([d["closed"] for d in rate["days"]], [1])

    def test_no_closes(self):
        rate = trajectory.close_rate([], D(2026, 12, 24))
        self.assertEqual((rate["mid"], rate["low"], rate["high"]), (0, 0, 0))


class QueuedWork(unittest.TestCase):
    def closed(self, hours, reason="COMPLETED", labels=(), number=5, kind=None):
        start = datetime.datetime(2026, 12, 20, tzinfo=datetime.timezone.utc)
        return {"number": number, "stateReason": reason, "labels": [{"name": l} for l in labels],
                "issueType": {"name": kind, "color": "RED"} if kind else None,
                "createdAt": start.isoformat().replace("+00:00", "Z"),
                "closedAt": (start + datetime.timedelta(hours=hours)).isoformat().replace("+00:00", "Z")}

    def test_counts_completed_work_that_waited(self):
        self.assertTrue(trajectory.queued_work(self.closed(30)))

    def test_leaves_out_same_session_issues(self):
        self.assertFalse(trajectory.queued_work(self.closed(3)))

    def test_leaves_out_not_planned_upstream_and_logs(self):
        self.assertFalse(trajectory.queued_work(self.closed(30, reason="NOT_PLANNED")))
        self.assertFalse(trajectory.queued_work(self.closed(30, labels=("upstream-julia",))))
        self.assertFalse(trajectory.queued_work(self.closed(30, number=39)))

    def test_reads_the_issue_type_before_the_fallback_lists(self):
        self.assertFalse(trajectory.queued_work(self.closed(30, kind="Upstream report")))
        self.assertFalse(trajectory.queued_work(self.closed(30, number=77, kind="Log")))
        # A type overrides the fallback: #39 typed Task is work, and so is a Bug with a stray label.
        self.assertTrue(trajectory.queued_work(self.closed(30, number=39, kind="Task")))
        self.assertTrue(trajectory.queued_work(self.closed(30, labels=("upstream-julia",), kind="Bug")))


class Types(unittest.TestCase):
    def test_upstream_of_reads_the_type_and_the_label_says_which(self):
        self.assertEqual(trajectory.upstream_of({"type": "Upstream report"}, ["upstream-rattle"]), "rattle")
        self.assertEqual(trajectory.upstream_of({"type": "Upstream report"}, []), "julia")
        self.assertIsNone(trajectory.upstream_of({"type": "Task"}, ["upstream-julia"]))
        self.assertEqual(trajectory.upstream_of({"type": None}, ["upstream-julia"]), "julia")
        self.assertIsNone(trajectory.upstream_of({"type": None}, ["bug"]))

    def test_is_log_reads_the_type(self):
        self.assertTrue(trajectory.is_log({"number": 1500, "type": "Log"}))
        self.assertFalse(trajectory.is_log({"number": 246, "type": "Task"}))
        self.assertTrue(trajectory.is_log({"number": 246, "type": None}))


class Forecast(unittest.TestCase):
    def test_open_layers_count_each_and_steady_throughput_is_exact(self):
        items = [item(1), item(2, layers=(True, False, False)), item(3)]
        hist = trajectory.forecast(items, [2] * 7, D(2026, 12, 24))
        self.assertEqual([i["queue"] for i in items], [1, 3, 4])
        self.assertTrue(hist["enough"])
        self.assertEqual((hist["mean"], hist["sd"]), (2, 0))
        # Two units every day: no margin at all.
        self.assertEqual(items[2]["eta"], {"from": "2026-12-26", "mid": "2026-12-26", "to": "2026-12-26",
                                           "days_from": 2, "days_mid": 2, "days_to": 2})
        self.assertEqual(items[0]["eta"]["days_mid"], 1)

    def test_not_enough_history_no_etas(self):
        items = [item(1), item(2)]
        for counts in ([], [9, 9], [1, 1, 1, 1]):  # no days, too few days, too few units
            hist = trajectory.forecast(items, counts, D(2026, 12, 24))
            self.assertFalse(hist["enough"], counts)
            self.assertEqual([i["eta"] for i in items], [None, None])
        self.assertEqual([i["queue"] for i in items], [1, 2])

    def test_deterministic_under_a_seed(self):
        counts = [2, 8, 11, 2, 0, 5, 3]
        a = trajectory.simulate(counts, [5, 40, 120], trials=300, seed=7)
        b = trajectory.simulate(counts, [5, 40, 120], trials=300, seed=7)
        self.assertEqual(a, b)
        self.assertNotEqual(a, trajectory.simulate(counts, [5, 40, 120], trials=300, seed=8))
        # A later threshold's median is never sooner.
        mids = [trajectory.percentile(ds, 50) for ds in a]
        self.assertEqual(mids, sorted(mids))

    def test_margin_follows_the_spread_and_the_length_of_the_history(self):
        def width(counts):
            ds = trajectory.simulate(counts, [60], trials=1000, seed=1)[0]
            return trajectory.percentile(ds, 90) - trajectory.percentile(ds, 10)
        steady, varied = [5, 5, 4, 6, 5, 5, 5], [0, 12, 1, 9, 0, 11, 2]
        self.assertLess(width(steady), width(varied))
        # The same mix of days, observed over a longer window, narrows the margin.
        self.assertLess(width(varied * 2), width(varied))

    def test_a_window_of_zeros_never_finishes(self):
        ds = trajectory.simulate([0, 0, 0], [1], trials=10, seed=1)[0]
        self.assertEqual(ds, [None] * 10)
        self.assertIsNone(trajectory.eta_of(ds, D(2026, 12, 24)))

    def test_beyond_the_horizon(self):
        # Some zero days and a short horizon: most trials finish within it, some don't.
        ds = trajectory.simulate([0, 0, 5, 5, 5], [10], trials=400, seed=3, horizon=4)[0]
        self.assertIn(None, ds)
        self.assertIsNone(ds[-1])  # unfinished trials sort last
        eta = trajectory.eta_of(ds, D(2026, 12, 24))
        self.assertIsNotNone(eta)
        self.assertIsNone(eta["to"])
        self.assertIsNone(eta["days_to"])

    def test_percentile_nearest_rank(self):
        ds = list(range(1, 11))
        self.assertEqual([trajectory.percentile(ds, p) for p in (10, 50, 90)], [1, 5, 9])
        self.assertEqual(trajectory.percentile([4], 90), 4)


class MilestoneEtas(unittest.TestCase):
    def test_statuses(self):
        queue = [dict(item(1), milestone="M1"), dict(item(2, layers=(False, False)), milestone="M2"),
                 dict(item(3), milestone="M1"), dict(item(4), milestone="M4")]
        trajectory.forecast(queue, [1] * 5, D(2026, 12, 24))
        ms = [{"title": t, "open": o, "closed": 1, "due": None}
              for t, o in (("M1", 2), ("M2", 1), ("M3", 0), ("M5", 3), ("M4", 1))]
        queue[3]["eta"] = None  # as if its median trial ran past the horizon
        hist = {"enough": True}
        out = {m["title"]: m for m in trajectory.milestone_etas(ms, queue, hist)}
        self.assertEqual({t: m["status"] for t, m in out.items()},
                         {"M1": "eta", "M2": "eta", "M3": "done", "M5": "unqueued", "M4": "beyond"})
        # M1's ETA is its last item's, #3, behind M2's two layers in rank order.
        self.assertEqual((out["M1"]["last"], out["M1"]["queue"], out["M1"]["left"]), (3, 4, 2))
        self.assertEqual(out["M1"]["eta"]["days_mid"], 4)
        self.assertEqual(out["M2"]["left"], 2)
        self.assertEqual(out["M1"]["short"], "M1")  # no name in the title: the code
        short = {m["title"]: m["status"] for m in trajectory.milestone_etas(ms, queue, {"enough": False})}
        self.assertEqual(short, {"M1": "history", "M2": "history", "M3": "done", "M5": "unqueued", "M4": "history"})


class ShortName(unittest.TestCase):
    def test_the_name_after_the_code(self):
        self.assertEqual(trajectory.short_name("M9 Parametric types"), "Parametric types")
        self.assertEqual(trajectory.short_name("M10: Exceptions and text"), "Exceptions and text")
        self.assertEqual(trajectory.short_name("T6 \u2014 TypeScript tooling"), "TypeScript tooling")
        self.assertEqual(trajectory.short_name("T1 Generative and differential testing"), "Generative and differential testing")

    def test_a_long_name_is_cut_at_a_break(self):
        self.assertEqual(trajectory.short_name("M8 Heap and arrays: vectors, dicts, sets and the GC barrier"), "Heap and arrays")
        # Long, with no break to cut at: kept whole.
        self.assertEqual(trajectory.short_name("M4 one two three four five six"), "one two three four five six")

    def test_falls_back_to_the_description_then_the_code(self):
        self.assertEqual(trajectory.short_name("M3", "Collections: arrays and dicts.\nMore."), "Collections")
        self.assertEqual(trajectory.short_name("M3", "A very long first sentence with no break at all in it"), "M3")
        self.assertEqual(trajectory.short_name("M3"), "M3")
        self.assertEqual(trajectory.short_name("Backlog"), "Backlog")


class PlanSteps(unittest.TestCase):
    def test_reads_headings_newest_first(self):
        comments = [
            {"body": "## Plan step 1 (2026-12-24): first cleanup\n\nThe cleanup.\n\nMore.", "createdAt": "2026-12-24T16:40:16Z", "url": "u1"},
            {"body": "A note, not a step.", "createdAt": "2026-12-24T17:00:00Z", "url": "u2"},
            {"body": "## Plan step 2: re-rank\n\nMoved M9 up.", "createdAt": "2026-12-25T09:00:00Z", "url": "u3"},
        ]
        steps = trajectory.plan_steps(comments)
        self.assertEqual([(s["n"], s["date"], s["title"], s["lead"]) for s in steps],
                         [(2, "2026-12-25", "re-rank", "Moved M9 up."), (1, "2026-12-24", "first cleanup", "The cleanup.")])


class StateOf(unittest.TestCase):
    def test_order_of_precedence(self):
        self.assertEqual(trajectory.state_of(item(1, labels=("decision",), status="In progress")), "decision")
        self.assertEqual(trajectory.state_of(item(1, status="In review")), "review")
        self.assertEqual(trajectory.state_of(item(1, labels=("status:in-progress",))), "progress")
        self.assertEqual(trajectory.state_of(item(1, status="In Progress")), "progress")
        self.assertEqual(trajectory.state_of(item(1, status="In Progress", labels=("status:ready-for-review",))), "review")
        self.assertEqual(trajectory.state_of(item(1, status="Todo", blockers=(4,))), "blocked")
        self.assertEqual(trajectory.state_of(item(1, status="Ready")), "ready")
        self.assertEqual(trajectory.state_of(item(1, status="Todo")), "backlog")


def issue(number, labels=(), open=True, parent=None, subs=(), type="Task", reason=None, closed=None):
    return {"number": number, "title": f"t{number}", "url": f"u{number}", "open": open, "reason": reason,
            "type": type, "labels": list(labels), "parent": parent, "closed": closed,
            "subs": [{"number": n, "title": f"t{n}", "url": f"u{n}", "done": d} for n, d in subs]}


def pr(number, title, body="", merged="2026-12-20"):
    return {"number": number, "title": title, "body": body, "url": f"p{number}", "mergedAt": merged}


class Bands(unittest.TestCase):
    def test_now_next_soon_later(self):
        states = [(1, "progress"), (2, "blocked"), (3, "decision")] + [(n, "ready") for n in range(10, 23)]
        band = trajectory.bands(states)
        self.assertEqual((band[1], band[2], band[3]), ("now", "later", "now"))
        self.assertEqual([n for n in range(10, 23) if band[n] == "next"], list(range(10, 20)))
        self.assertEqual([n for n in range(10, 23) if band[n] == "soon"], [20, 21])
        self.assertEqual(band[22], "later")

    def test_a_claim_after_next_is_still_now(self):
        band = trajectory.bands([(n, "backlog") for n in range(12)] + [(99, "review")])
        self.assertEqual(band[99], "now")


class QueueOf(unittest.TestCase):
    def item(self, number, parent=None, type="Task", labels=()):
        return {"number": number, "title": f"t{number}", "url": f"u{number}", "type": type, "labels": list(labels),
                "parent": parent, "status": None}

    def test_an_epics_tasks_are_queued_and_a_tasks_layers_are_not(self):
        items = [self.item(1, type="Epic"), self.item(2, parent=1), self.item(3, parent=2),
                 self.item(4, labels=("epic",), type=None), self.item(5, parent=4),
                 self.item(6, parent=99),  # a parent that is closed, or outside the project
                 self.item(7, type="Log"), self.item(8, type="Upstream report", labels=("upstream-rattle",))]
        queue, upstream, parked = trajectory.queue_of(items)
        self.assertEqual([i["number"] for i in queue], [1, 2, 4, 5, 6])
        self.assertEqual([i["number"] for i in upstream["rattle"]], [8])
        self.assertEqual(parked, [])

    def test_handoff_and_float_stay_out_of_the_queue(self):
        items = [dict(self.item(1), status="Handoff"), dict(self.item(2, labels=("float",)), status="Backlog"),
                 dict(self.item(3, labels=("handoff",)), status="Ready"),  # triaged: in the queue
                 dict(self.item(4), status="Float")]
        queue, _, parked = trajectory.queue_of([dict(i, status=i.get("status")) for i in items])
        self.assertEqual([i["number"] for i in queue], [3])
        self.assertEqual([(i["number"], i["parked"]) for i in parked], [(1, "handoff"), (2, "float"), (4, "float")])

    def test_handoff_view_ages_and_keeps_the_stack_order(self):
        pr = lambda n, base, head, parked: {"number": n, "title": f"t{n}", "url": f"p{n}", "author": "napes",
                                            "mergeable": "MERGEABLE", "parked": parked, "created": "2026-12-20T01:00:00Z",
                                            "base": base, "head": head}
        stacks = [{"base": "main", "main": True, "prs": [pr(5, "main", "a", "float"), pr(6, "a", "b", "float")]}]
        view = trajectory.handoff_view([], stacks, D(2026, 12, 24))
        self.assertEqual([(p["number"], p["age"], p["parked"]) for p in view["stacks"][0]["prs"]],
                         [(5, 4, "float"), (6, 4, "float")])

    def test_handoff_and_float_are_counted_apart(self):
        pr = lambda n, parked: {"number": n, "title": f"t{n}", "url": f"p{n}", "parked": parked, "created": None}
        stacks = [{"base": "main", "main": True, "prs": [pr(5, "float"), pr(6, "handoff"), pr(7, None)]},
                  {"base": "main", "main": True, "prs": [pr(8, "float")]}]
        issues = [{"number": 9, "parked": "handoff"}, {"number": 10, "parked": "handoff"}, {"number": 11, "parked": "float"}]
        view = trajectory.handoff_view(issues, stacks, D(2026, 12, 24))
        # #7 is only the base of a parked PR: in neither count.
        self.assertEqual(view["counts"], {"handoff": {"prs": 1, "issues": 2}, "float": {"prs": 2, "issues": 1}})


class DomainMap(unittest.TestCase):
    def test_reads_the_fenced_block(self):
        body = 'Intro.\n\n```domains\n[{"id": "types", "name": "Types", "group": "julia", "expected": 40,' \
               ' "summary": "s", "basis": "b"}, {"id": "ci", "expected": "5"}]\n```\n\nAfter.'
        self.assertEqual(trajectory.domain_map(body), [
            {"id": "types", "name": "Types", "group": "julia", "expected": 40, "summary": "s", "basis": "b"},
            {"id": "ci", "name": "ci", "group": "tooling", "expected": 5, "summary": "", "basis": ""}])

    def test_no_block(self):
        self.assertEqual(trajectory.domain_map("```json\n[]\n```"), [])
        self.assertEqual(trajectory.domain_map(None), [])


class PrRefs(unittest.TestCase):
    def test_title_tokens(self):
        known = {1224, 22, 1}
        self.assertEqual(trajectory.pr_refs(pr(1, "types: x, #1224 layer 4b-2"), known), {1224})
        self.assertEqual(trajectory.pr_refs(pr(1, "fix #22 and #1"), known), {22, 1})
        self.assertEqual(trajectory.pr_refs(pr(1, "see #12245 and a#22 and x/#1"), known), set())

    def test_body_only_by_keyword_when_the_title_has_none(self):
        known = {1224, 1340, 1264}
        self.assertEqual(trajectory.pr_refs(pr(1, "types bounds", "Layer 4a of #1224.\nSee #1340."), known), {1224})
        self.assertEqual(trajectory.pr_refs(pr(1, "gate", "Closes #1264. For #1224."), known), {1264, 1224})
        self.assertEqual(trajectory.pr_refs(pr(1, "#1224 x", "Closes #1264."), known), {1224})
        self.assertEqual(trajectory.pr_refs(pr(1, "y", None), known), set())


class Domains(unittest.TestCase):
    DMAP = [{"id": "types", "name": "Types", "group": "julia", "expected": 20, "summary": "", "basis": ""},
            {"id": "ci", "name": "CI", "group": "tooling", "expected": 2, "summary": "", "basis": ""}]

    def run_it(self, issues, prs, band=None, info=None):
        out = trajectory.domains(self.DMAP, issues, prs, band or {}, info or {})
        return {d["id"]: d for d in out}

    def test_done_scheduled_pending_and_unplanned(self):
        issues = [
            issue(1, ("domain:types", "area:types"), open=False, closed="2026-12-20"),
            issue(2, ("domain:types", "area:types"), open=False, closed="2026-12-22"),
            issue(3, ("domain:types", "area:eval"), subs=((30, True), (31, False), (32, False))),
            issue(30, ("domain:types",), open=False, parent=3), issue(31, ("domain:types",), parent=3),
            issue(32, ("domain:types",), parent=3),
            issue(4, ("domain:types", "area:types")),
        ]
        prs = [pr(100, "a, #1"), pr(101, "b, #1"), pr(102, "c, #1"), pr(103, "d", "Closes #30."), pr(104, "e, #2")]
        d = self.run_it(issues, prs, band={3: "next", 4: "later"}, info={3: {"queue": 1, "eta": {"from": "x"}}})["types"]
        # Done: #1's three PRs, #2's one, #3's layer #30. Scheduled: #3's two open layers.
        # Pending: #4, estimated at the mean of the closed chunks' sizes (2) less none done.
        self.assertEqual((d["done"], d["scheduled"], d["pending"], d["unplanned"], d["over"]), (5, 2, 2, 11, False))
        self.assertEqual(d["mean"], 2)
        chunks = {c["number"]: c for a in d["areas"] for c in a["chunks"]}
        self.assertEqual(set(chunks), {1, 2, 3, 4})  # the layers #30-#32 are inside #3, not chunks
        self.assertEqual(chunks[3]["state"], "scheduled")
        self.assertEqual((chunks[3]["layers_done"], chunks[3]["layers_left"], chunks[3]["estimated"]), (1, 2, False))
        self.assertEqual([p["number"] for p in chunks[3]["prs"]], [103])
        self.assertEqual(chunks[3]["eta"], {"from": "x"})
        self.assertEqual((chunks[4]["state"], chunks[4]["layers_left"], chunks[4]["estimated"]), ("pending", 2, True))
        self.assertEqual([a["area"] for a in d["areas"]], ["area:eval", "area:types"])
        # In an area: open chunks by rank, then done ones newest first.
        self.assertEqual([c["number"] for c in d["areas"][1]["chunks"]], [4, 2, 1])

    def test_over_and_a_closed_chunk_with_no_pr_counts_one(self):
        issues = [issue(n, ("domain:ci", "area:testing"), open=False) for n in (1, 2, 3)]
        d = self.run_it(issues, [])["ci"]
        self.assertEqual((d["done"], d["unplanned"], d["over"]), (3, 0, True))

    def test_unassigned_catches_missing_and_unknown_domains(self):
        issues = [issue(1), issue(2, ("domain:nope",)), issue(3, ("domain:ci",))]
        out = trajectory.domains(self.DMAP, issues, [], {}, {})
        self.assertEqual([d["id"] for d in out], ["types", "ci", "unassigned"])
        un = out[-1]
        self.assertEqual((un["group"], un["expected"], un["chunks"]), ("unassigned", 0, 2))
        self.assertEqual(un["areas"][0]["area"], "(no area)")

    def test_logs_upstream_epics_and_not_planned_are_not_chunks(self):
        issues = [issue(1, type="Log"), issue(2, ("upstream-julia",), type=None), issue(3, type="Upstream report"),
                  issue(4, ("epic",), subs=((5, False),)), issue(5, ("domain:ci",), parent=4),
                  issue(6, ("domain:ci",), open=False, reason="NOT_PLANNED")]
        out = trajectory.domains(self.DMAP, issues, [], {}, {})
        self.assertEqual([d["id"] for d in out], ["types", "ci"])  # no Unassigned: nothing lands there
        self.assertEqual([c["number"] for a in out[1]["areas"] for c in a["chunks"]], [5])  # an epic's task is a chunk

    def test_no_closed_chunks_estimates_one(self):
        d = self.run_it([issue(1, ("domain:ci",))], [])["ci"]
        self.assertEqual((d["pending"], d["mean"]), (1, 1))


if __name__ == "__main__":
    unittest.main()
