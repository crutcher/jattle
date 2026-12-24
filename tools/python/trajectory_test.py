"""Tests for trajectory.py's pure parts: the close rate, what counts toward it, the forecast, the
planning log's steps and the queue state."""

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
    def test_open_layers_count_each(self):
        items = [item(1), item(2, layers=(True, False, False)), item(3)]
        trajectory.forecast(items, {"low": 7, "high": 14}, D(2026, 12, 24))
        self.assertEqual([i["queue"] for i in items], [1, 3, 4])
        self.assertEqual(items[2]["eta"], {"from": "2026-12-26", "to": "2026-12-28"})

    def test_no_rate_no_dates(self):
        items = trajectory.forecast([item(1)], {"low": 0, "high": 0}, D(2026, 12, 24))
        self.assertIsNone(items[0]["eta"])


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


if __name__ == "__main__":
    unittest.main()
