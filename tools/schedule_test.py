"""Tests of tools/schedule.py against a project kept in memory, without the network.

    python3 -m unittest discover -s tools -p '*_test.py'
"""

import contextlib
import io
import unittest

import schedule


class FakeProject:
    """Answers schedule.py's GraphQL calls from a list of items in their manual order."""

    def __init__(self, rows):
        # rows: (number, rank, state)
        self.items = [{"id": f"I{n}", "number": n, "rank": r, "state": s} for n, r, s in rows]
        self.writes = 0

    def __call__(self, query, **v):
        if "projectsV2" in query:
            return {"user": {"projectsV2": {"nodes": [
                {"id": "P", "title": "Another project", "fields": {"nodes": []}},
                {"id": "P1", "title": schedule.TITLE, "fields": {"nodes": [
                    {"id": "F1", "name": schedule.RANK}, {"id": "F2", "name": schedule.ITERATION}, {}]}}]}}}
        if "items(first" in query:
            return {"node": {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
                {"id": i["id"], "rank": None if i["rank"] is None else {"number": float(i["rank"])},
                 "iteration": {"title": "Iteration 1"} if i["number"] == 7 else {},
                 "content": {"number": i["number"], "title": f"Issue {i['number']}", "state": i["state"],
                             "url": f"u/{i['number']}"}} for i in self.items]}}}
        if "repository(" in query:
            return {"repository": {"issue": {"id": f"C{v['n']}"}}}
        self.writes += 1
        if "addProjectV2ItemById" in query:
            n = int(v["c"][1:])
            self.items.append({"id": f"I{n}", "number": n, "rank": None, "state": "OPEN"})
            return {"addProjectV2ItemById": {"item": {"id": f"I{n}"}}}
        if "updateProjectV2ItemPosition" in query:
            item = next(i for i in self.items if i["id"] == v["i"])
            self.items.remove(item)
            at = 0 if "a" not in v else self.items.index(next(i for i in self.items if i["id"] == v["a"])) + 1
            self.items.insert(at, item)
            return {}
        if "updateProjectV2ItemFieldValue" in query:
            assert v["f"] == "F1"
            next(i for i in self.items if i["id"] == v["i"])["rank"] = v["v"]
            return {}
        raise AssertionError(query)

    def order(self):
        return [(i["number"], i["rank"]) for i in self.items if i["state"] == "OPEN"]


class ScheduleTest(unittest.TestCase):
    def setUp(self):
        self.saved = schedule.graphql

    def tearDown(self):
        schedule.graphql = self.saved

    def use(self, rows):
        schedule.graphql = fake = FakeProject(rows)
        return fake, schedule.project()

    def test_resequence_keeps_a_rising_run_and_fills_between(self):
        self.assertEqual(schedule.resequence([10, 20, 30]), {})
        self.assertEqual(schedule.resequence([10, None, 20]), {1: 15})
        self.assertEqual(schedule.resequence([10, 20, None, None]), {2: 30, 3: 40})
        # One item dragged up: only it changes.
        self.assertEqual(schedule.resequence([10, 40, 20, 30]), {1: 15})
        self.assertEqual(schedule.resequence([40, 10, 20, 30]), {0: 5})
        # Equal ranks aren't an order: one of them moves.
        ranks = [10, 10, 20]
        for k, r in schedule.resequence(ranks).items():
            ranks[k] = r
        self.assertEqual(ranks, sorted(set(ranks)))
        # No room between 10 and 11: everything is renumbered.
        self.assertEqual(schedule.resequence([10, None, 11]), {1: 20, 2: 30})

    def test_list_reads_the_dragged_order_and_skips_closed_issues(self):
        fake, proj = self.use([(5, 10, "OPEN"), (9, 20, "CLOSED"), (7, 30, "OPEN"), (3, None, "OPEN")])
        rows = schedule.scheduled(proj)
        self.assertEqual([(r["place"], r["number"], r["rank"]) for r in rows], [(1, 5, 10), (2, 7, 30), (3, 3, None)])
        self.assertEqual(rows[1]["iteration"], "Iteration 1")

    def test_move_after_takes_the_gap_and_changes_nothing_else(self):
        fake, proj = self.use([(5, 10, "OPEN"), (6, 20, "OPEN"), (7, 30, "OPEN"), (8, 40, "OPEN")])
        schedule.move(proj, 8, 5)
        self.assertEqual(fake.order(), [(5, 10), (8, 15), (6, 20), (7, 30)])
        schedule.move(proj, 7, None)
        self.assertEqual(fake.order()[0], (7, 5))

    def test_a_moved_issue_takes_the_new_rank_not_its_neighbour(self):
        fake, proj = self.use([(5, 10, "OPEN"), (6, 20, "OPEN"), (7, 30, "OPEN")])
        schedule.move(proj, 5, 6)
        self.assertEqual(fake.order(), [(6, 20), (5, 25), (7, 30)])

    def test_add_puts_a_new_issue_last(self):
        fake, proj = self.use([(5, 10, "OPEN"), (6, 20, "OPEN")])
        schedule.add(proj, 12)
        self.assertEqual(fake.order(), [(5, 10), (6, 20), (12, 30)])
        writes, said = fake.writes, io.StringIO()
        with contextlib.redirect_stdout(said):
            schedule.add(proj, 12)
        self.assertEqual(fake.writes, writes)
        self.assertIn("already", said.getvalue())

    def test_sync_follows_a_drag_in_the_project(self):
        fake, proj = self.use([(5, 10, "OPEN"), (7, 30, "OPEN"), (6, 20, "OPEN"), (8, 40, "OPEN")])
        self.assertEqual(schedule.sync(proj), {7: 15})
        self.assertEqual(schedule.sync(proj), {})


if __name__ == "__main__":
    unittest.main()
