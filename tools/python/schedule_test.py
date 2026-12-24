"""Tests of tools/python/schedule.py against a project kept in memory, without the network.

    python3 -m unittest discover -s tools/python -p '*_test.py'
"""

import contextlib
import io
import re
import unittest

import schedule


class FakeProject:
    """Answers schedule.py's GraphQL calls from a list of items in their manual order."""

    def __init__(self, rows, iterations=3, refuse_new_iterations=False):
        # rows: (number, rank, state), or (number, rank, state, {milestone, epic, blockers, iteration})
        self.items = []
        for n, r, s, *more in rows:
            more = more[0] if more else {}
            self.items.append({"id": f"I{n}", "number": n, "rank": r, "state": s,
                               "milestone": more.get("milestone"), "epic": more.get("epic", False),
                               "blockers": more.get("blockers", []), "iteration": more.get("iteration"),
                               "kind": more.get("kind")})
        self.iterations = [{"id": f"it{k}", "title": f"Iteration {k}", "startDate": f"2027-01-{7 * k:02d}",
                            "duration": 14} for k in range(1, iterations + 1)]
        self.refuse = refuse_new_iterations
        self.writes = 0

    def config(self):
        return {"duration": 14, "iterations": self.iterations, "completedIterations": []}

    def __call__(self, query, **v):
        if "projectsV2" in query:
            return {"user": {"projectsV2": {"nodes": [
                {"id": "P", "title": "Another project", "fields": {"nodes": []}},
                {"id": "P1", "title": schedule.TITLE, "fields": {"nodes": [
                    {"id": "F1", "name": schedule.RANK},
                    {"id": "F2", "name": schedule.ITERATION, "configuration": self.config()},
                    {"id": "F3", "name": schedule.KIND, "options": [{"id": f"o{k}", "name": k} for k in schedule.KINDS]},
                    {}]}}]}}}
        if "items(first" in query:
            by_number = {i["number"]: i for i in self.items}
            by_id = {it["id"]: it for it in self.iterations}

            def iteration(i):
                it = by_id.get(i["iteration"])
                return {"title": it["title"], "iterationId": it["id"], "startDate": it["startDate"]} if it else {}

            return {"node": {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
                {"id": i["id"], "rank": None if i["rank"] is None else {"number": float(i["rank"])},
                 "iteration": iteration(i), "kind": {"name": i["kind"]} if i["kind"] else None,
                 "content": {"number": i["number"], "title": f"Issue {i['number']}", "state": i["state"],
                             "url": f"u/{i['number']}",
                             "milestone": {"title": i["milestone"]} if i["milestone"] else None,
                             "labels": {"nodes": [{"name": "epic"}] if i["epic"] else [{"name": "bug"}]},
                             "blockedBy": {"nodes": [
                                 {"number": b, "state": by_number[b]["state"] if b in by_number else "OPEN",
                                  "repository": {"nameWithOwner": f"{schedule.OWNER}/{schedule.REPO}"}}
                                 for b in i["blockers"]]}}} for i in self.items]}}}
        if "repository(" in query:
            return {"repository": {"issue": {"id": f"C{v['n']}"}}}
        self.writes += 1
        if "addProjectV2ItemById" in query:
            n = int(v["c"][1:])
            self.items.append({"id": f"I{n}", "number": n, "rank": None, "state": "OPEN", "milestone": None,
                               "epic": False, "blockers": [], "iteration": None, "kind": None})
            return {"addProjectV2ItemById": {"item": {"id": f"I{n}"}}}
        if "updateProjectV2ItemPosition" in query:
            item = next(i for i in self.items if i["id"] == v["i"])
            self.items.remove(item)
            at = 0 if "a" not in v else self.items.index(next(i for i in self.items if i["id"] == v["a"])) + 1
            self.items.insert(at, item)
            return {}
        if "updateProjectV2ItemFieldValue" in query:
            item = next(i for i in self.items if i["id"] == v["i"])
            if v["f"] == "F1":
                item["rank"] = v["v"]
            elif v["f"] == "F3":
                item["kind"] = v["o"][1:]
            else:
                assert v["f"] == "F2" and any(it["id"] == v["v"] for it in self.iterations), v
                item["iteration"] = v["v"]
            return {}
        if "updateProjectV2Field(" in query:
            assert v["f"] == "F2"
            if self.refuse:
                raise SystemExit("refused")
            # GitHub replaces the whole configuration: an iteration sent without its id gets a new one.
            given = re.findall(r'\{(?:id: "([^"]*)", )?title: "([^"]*)", startDate: "([^"]*)", duration: (\d+)\}', query)
            fresh = iter(range(100, 200))
            self.iterations = [{"id": i or f"it{next(fresh)}", "title": t, "startDate": d, "duration": int(n)}
                               for i, t, d, n in given]
            return {"updateProjectV2Field": {"projectV2Field": {"configuration": self.config()}}}
        raise AssertionError(query)

    def order(self):
        return [(i["number"], i["rank"]) for i in self.items if i["state"] == "OPEN"]

    def placed(self):
        """Each open issue's iteration, by title."""
        titles = {it["id"]: it["title"] for it in self.iterations}
        return {i["number"]: titles.get(i["iteration"]) for i in self.items if i["state"] == "OPEN"}


class ScheduleTest(unittest.TestCase):
    def setUp(self):
        self.saved = schedule.graphql

    def tearDown(self):
        schedule.graphql = self.saved

    def use(self, rows, **options):
        schedule.graphql = fake = FakeProject(rows, **options)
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
        fake, proj = self.use([(5, 10, "OPEN"), (9, 20, "CLOSED"), (7, 30, "OPEN", {"iteration": "it1"}),
                               (3, None, "OPEN")])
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
        self.assertEqual(schedule.sync(proj)[0], {7: 15})
        self.assertEqual(schedule.sync(proj)[0], {})

    # ---- Iterations, derived from the order

    def sync(self, rows, per, **options):
        """Syncs a project of `rows` with `per` tasks an iteration; returns the fake, its iterations
        by issue, the conflicts and the overflow."""
        fake, proj = self.use(rows, **options)
        _, _, clashes, overflow = schedule.sync(proj, per=per)
        return fake, fake.placed(), clashes, overflow

    def test_tasks_fill_each_iteration_up_to_its_capacity_in_order(self):
        rows = [(n, 10 * n, "OPEN") for n in range(1, 8)]
        fake, placed, clashes, _ = self.sync(rows, per=3)
        self.assertEqual(placed, {1: "Iteration 1", 2: "Iteration 1", 3: "Iteration 1", 4: "Iteration 2",
                                  5: "Iteration 2", 6: "Iteration 2", 7: "Iteration 3"})
        self.assertEqual(clashes, [])
        # A closed issue takes no room.
        _, placed, _, _ = self.sync([(1, 10, "OPEN"), (2, 20, "CLOSED"), (3, 30, "OPEN")], per=2)
        self.assertEqual(placed, {1: "Iteration 1", 3: "Iteration 1"})

    def test_a_blocker_pushes_an_issue_past_its_iteration(self):
        rows = [(1, 10, "OPEN"), (2, 20, "OPEN", {"blockers": [1]}), (3, 30, "OPEN", {"blockers": [2]}),
                (4, 40, "OPEN")]
        _, placed, clashes, _ = self.sync(rows, per=8)
        self.assertEqual(placed, {1: "Iteration 1", 2: "Iteration 2", 3: "Iteration 3", 4: "Iteration 1"})
        self.assertEqual(clashes, [])
        # A full iteration pushes it further.
        rows = [(1, 10, "OPEN"), (5, 15, "OPEN"), (6, 16, "OPEN"), (2, 20, "OPEN", {"blockers": [1]})]
        _, placed, _, _ = self.sync(rows, per=2)
        self.assertEqual(placed[2], "Iteration 2")
        self.assertEqual(placed[6], "Iteration 2")

    def test_a_blocker_that_is_closed_or_outside_the_project_is_ignored(self):
        rows = [(1, 10, "CLOSED"), (2, 20, "OPEN", {"blockers": [1, 99]})]
        _, placed, clashes, _ = self.sync(rows, per=8)
        self.assertEqual(placed, {2: "Iteration 1"})
        self.assertEqual(clashes, [])

    def test_an_issue_ranked_above_its_blocker_is_placed_before_it_and_named(self):
        rows = [(2, 10, "OPEN", {"blockers": [1]}), (3, 20, "OPEN"), (1, 30, "OPEN")]
        _, placed, clashes, _ = self.sync(rows, per=2)
        self.assertEqual(placed, {2: "Iteration 1", 3: "Iteration 1", 1: "Iteration 2"})
        self.assertEqual(clashes, [(2, 1)])

    def test_an_epic_follows_its_milestones_last_task_and_takes_no_room(self):
        m, n = {"milestone": "M1"}, {"milestone": "M2"}
        rows = [(10, 10, "OPEN", {"milestone": "M1", "epic": True, "blockers": [1, 2, 3]}),
                (1, 20, "OPEN", m), (2, 30, "OPEN", m), (4, 40, "OPEN", n), (3, 50, "OPEN", m),
                # M2's epic goes with its task, #4, into its blocker's iteration.
                (20, 60, "OPEN", {"milestone": "M2", "epic": True, "blockers": [10]}),
                # An epic with no open task in its milestone (or with no milestone): the iteration
                # after its blockers, epics among them.
                (30, 70, "OPEN", {"milestone": "M3", "epic": True, "blockers": [3]}),
                (40, 80, "OPEN", {"epic": True, "blockers": [30]}),
                (50, 90, "OPEN", {"milestone": "M5", "epic": True})]
        _, placed, clashes, _ = self.sync(rows, per=2)
        self.assertEqual(placed, {10: "Iteration 2", 1: "Iteration 1", 2: "Iteration 1", 4: "Iteration 2",
                                  3: "Iteration 2", 20: "Iteration 2", 30: "Iteration 3", 40: "Iteration 4",
                                  50: "Iteration 1"})
        # An epic sharing its blocker's iteration isn't before it; a task sharing one is.
        self.assertEqual(clashes, [])
        self.assertEqual(schedule.conflicts(
            [{"number": 1, "epic": False, "blockers": []}, {"number": 2, "epic": False, "blockers": [1]}],
            {1: 0, 2: 0}), [(2, 1)])

    def test_an_epic_blocking_a_task_holds_it_after_its_milestones_tasks(self):
        rows = [(1, 10, "OPEN", {"milestone": "M1"}), (10, 20, "OPEN", {"milestone": "M1", "epic": True}),
                (2, 30, "OPEN", {"milestone": "M2", "blockers": [10]})]
        _, placed, _, _ = self.sync(rows, per=8)
        self.assertEqual(placed, {1: "Iteration 1", 10: "Iteration 1", 2: "Iteration 2"})

    def test_an_epic_waits_for_a_blocker_outside_its_milestone(self):
        # #1341: M1's last task is in iteration 1, but the epic's blocker #5, of M2, is in iteration 2.
        rows = [(1, 10, "OPEN", {"milestone": "M1"}), (4, 20, "OPEN", {"milestone": "M2"}),
                (5, 30, "OPEN", {"milestone": "M2"}),
                (10, 40, "OPEN", {"milestone": "M1", "epic": True, "blockers": [1, 5]})]
        _, placed, clashes, _ = self.sync(rows, per=2)
        self.assertEqual(placed, {1: "Iteration 1", 4: "Iteration 1", 5: "Iteration 2", 10: "Iteration 2"})
        self.assertEqual(clashes, [])

    def test_more_iterations_are_added_keeping_the_old_ones(self):
        fake, proj = self.use([(n, 10 * n, "OPEN", {"iteration": "it2"}) for n in range(1, 6)], iterations=2)
        _, _, _, overflow = schedule.sync(proj, per=1)
        self.assertEqual(overflow, [])
        self.assertEqual([(it["title"], it["startDate"]) for it in fake.iterations],
                         [("Iteration 1", "2027-01-07"), ("Iteration 2", "2027-01-14"), ("Iteration 3", "2027-01-28"),
                          ("Iteration 4", "2027-02-11"), ("Iteration 5", "2027-02-25")])
        # The old iterations keep their ids, so the issues in them keep their places.
        self.assertEqual([it["id"] for it in fake.iterations[:2]], ["it1", "it2"])
        self.assertEqual(fake.placed(), {n: f"Iteration {n}" for n in range(1, 6)})
        # #2 was already in Iteration 2: only the other four are written, besides the field.
        self.assertEqual(fake.writes, 1 + 4)

    def test_when_github_refuses_more_iterations_the_overflow_goes_in_the_last(self):
        rows = [(n, 10 * n, "OPEN") for n in range(1, 6)]
        with contextlib.redirect_stderr(io.StringIO()) as said:
            fake, placed, _, overflow = self.sync(rows, per=2, iterations=2, refuse_new_iterations=True)
        self.assertIn("couldn't add iterations", said.getvalue())
        self.assertEqual(len(fake.iterations), 2)
        self.assertEqual(overflow, [5])
        self.assertEqual(placed, {1: "Iteration 1", 2: "Iteration 1", 3: "Iteration 2", 4: "Iteration 2",
                                  5: "Iteration 2"})

    def test_sync_writes_an_iteration_only_when_it_changes(self):
        rows = [(n, 10 * n, "OPEN") for n in range(1, 6)]
        fake, proj = self.use(rows)
        _, changed, _, _ = schedule.sync(proj, per=2)
        self.assertEqual(len(changed), 5)
        writes = fake.writes
        self.assertEqual(schedule.sync(proj, per=2)[1], {})
        self.assertEqual(fake.writes, writes)
        # A drag moves only the issues whose iteration it changes.
        schedule.move(proj, 5, None, per=2)
        self.assertEqual(fake.placed(), {5: "Iteration 1", 1: "Iteration 1", 2: "Iteration 2", 3: "Iteration 2",
                                         4: "Iteration 3"})

    # ---- Kinds (the introspection:meta:feature budget)

    def test_add_sets_the_kind_and_list_reads_it(self):
        fake, proj = self.use([(1, 10, "OPEN")])
        with contextlib.redirect_stdout(io.StringIO()):
            schedule.add(proj, 2, kind="Meta")
        self.assertEqual([(r["number"], r["kind"]) for r in schedule.scheduled(proj)], [(1, None), (2, "Meta")])
        schedule.set_kind(proj, "I1", "Feature")
        self.assertEqual(schedule.scheduled(proj)[0]["kind"], "Feature")

    def test_next_takes_the_first_that_can_start_of_the_kind(self):
        fake, proj = self.use([(1, 10, "OPEN", {"kind": "Feature", "blockers": [3]}),
                               (2, 20, "OPEN", {"kind": "Meta", "epic": True}),
                               (3, 30, "OPEN", {"kind": "Feature"}),
                               (4, 40, "OPEN", {"kind": "Meta"}),
                               (5, 50, "CLOSED", {"kind": "Introspection"})])
        rows = schedule.scheduled(proj)
        self.assertEqual(schedule.next_item(rows)["number"], 3)          # #1 waits on #3
        self.assertEqual(schedule.next_item(rows, "Meta")["number"], 4)  # #2 is an epic
        self.assertIsNone(schedule.next_item(rows, "Introspection"))     # #5 is closed

    def test_an_unknown_kind_is_refused(self):
        fake, proj = self.use([(1, 10, "OPEN")])
        with self.assertRaises(SystemExit):
            schedule.set_kind(proj, "I1", "Chore")

    def test_next_iterations_continue_the_titles_and_dates(self):
        its = [{"title": "Sprint 9", "start": "2026-12-28", "duration": 7}]
        self.assertEqual(schedule.next_iterations(its, 2),
                         [{"title": "Sprint 10", "start": "2027-01-04", "duration": 7},
                          {"title": "Sprint 11", "start": "2027-01-11", "duration": 7}])


if __name__ == "__main__":
    unittest.main()


class CheckTest(unittest.TestCase):
    """`check` resolves the names schedule.py looks up (spill 041)."""

    def setUp(self):
        self.saved = (schedule.graphql, schedule.subprocess.run)
        schedule.subprocess.run = lambda *a, **k: subprocess_result(0, "", "")

    def tearDown(self):
        schedule.graphql, schedule.subprocess.run = self.saved

    def projects(self, nodes):
        schedule.graphql = lambda query, **v: {"user": {"projectsV2": {"nodes": nodes}}}

    def test_all_resolve(self):
        self.projects([{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [{"id": "r", "name": "Rank"}, {"id": "i", "name": "Iteration"}, {"id": "k", "name": "Kind", "options": [{"id": "a", "name": "Feature"}, {"id": "b", "name": "Meta"}, {"id": "c", "name": "Introspection"}]}]}}])
        self.assertEqual(schedule.check(), [])

    def test_a_missing_kind_option(self):
        self.projects([{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [{"id": "r", "name": "Rank"}, {"id": "i", "name": "Iteration"},
            {"id": "k", "name": "Kind", "options": [{"id": "a", "name": "Feature"}, {"id": "b", "name": "Meta"}]}]}}])
        self.assertEqual(schedule.check(), ["option 'Introspection' of field 'Kind'"])

    def test_a_renamed_project_is_missing(self):
        self.projects([{"id": "P", "title": "Old schedule", "fields": {"nodes": []}}])
        self.assertEqual(schedule.check(), [f"project {schedule.TITLE!r} of {schedule.OWNER}"])

    def test_a_missing_field(self):
        self.projects([{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [{"id": "r", "name": "Rank"}]}}])
        self.assertEqual(schedule.check(), [f"field 'Iteration' of project {schedule.TITLE!r}",
                                            f"field 'Kind' of project {schedule.TITLE!r}"])

    def test_a_missing_repository(self):
        schedule.subprocess.run = lambda *a, **k: subprocess_result(1, "", "GraphQL: Could not resolve to a Repository")
        self.projects([{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [{"id": "r", "name": "Rank"}, {"id": "i", "name": "Iteration"}, {"id": "k", "name": "Kind", "options": [{"id": "a", "name": "Feature"}, {"id": "b", "name": "Meta"}, {"id": "c", "name": "Introspection"}]}]}}])
        self.assertEqual(schedule.check(), [f"repository {schedule.OWNER}/{schedule.REPO}"])

    def test_no_network_is_an_error_not_a_missing_name(self):
        schedule.subprocess.run = lambda *a, **k: subprocess_result(1, "", "error connecting to api.github.com")
        with self.assertRaises(OSError):
            schedule.check()


def subprocess_result(code, out, err):
    import types
    return types.SimpleNamespace(returncode=code, stdout=out, stderr=err)


class AuditTest(unittest.TestCase):
    """`audit` lists what keeps the schedule from showing the work."""

    NOW = schedule.datetime.datetime(2027, 1, 10, tzinfo=schedule.datetime.timezone.utc)

    def row(self, n, **more):
        r = {"number": n, "milestone": None, "epic": False, "blockers": [], "kind": "Feature"}
        r.update(more)
        return r

    def issue(self, n, labels=(), updated="2027-01-10T00:00:00Z"):
        return {"number": n, "labels": list(labels), "updatedAt": updated}

    def test_a_clean_schedule_lists_nothing(self):
        rows = [self.row(1, milestone="M1"), self.row(2, milestone="M1", epic=True)]
        found = schedule.audit(rows, [self.issue(1), self.issue(2)], self.NOW)
        self.assertEqual(found, {"missing": [], "no_kind": [], "no_task": [], "conflicts": [], "stale": []})

    def test_an_issue_outside_the_project_is_missing(self):
        found = schedule.audit([self.row(1)], [self.issue(1), self.issue(7), self.issue(3)], self.NOW)
        self.assertEqual(found["missing"], [3, 7])

    def test_no_kind(self):
        found = schedule.audit([self.row(1), self.row(2, kind=None)], [], self.NOW)
        self.assertEqual(found["no_kind"], [2])

    def test_an_epic_whose_tasks_are_all_done(self):
        rows = [self.row(5, milestone="M2", epic=True), self.row(6, milestone="M3"), self.row(7, milestone="M3", epic=True)]
        self.assertEqual(schedule.audit(rows, [], self.NOW)["no_task"], [5])

    def test_an_issue_before_its_blocker(self):
        rows = [self.row(1, blockers=[2]), self.row(2)]
        self.assertEqual(schedule.audit(rows, [], self.NOW)["conflicts"], [(1, 2)])

    def test_stale_in_progress(self):
        repo = [self.issue(1, ["status:in-progress"], "2027-01-07T00:00:00Z"),
                self.issue(2, ["status:in-progress"], "2027-01-09T12:00:00Z"),
                self.issue(3, [], "2027-01-01T00:00:00Z")]
        self.assertEqual(schedule.audit([], repo, self.NOW)["stale"], [1])
