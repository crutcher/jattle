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

    TODAY = ("Todo", "In Progress", "Done")
    QUEUE = ("Backlog", "Ready", "In progress", "In review", "Done")

    def __init__(self, rows, iterations=3, refuse_new_iterations=False, statuses=TODAY, agent_field=True, prs=()):
        # rows: (number, rank, state), or (number, rank, state, {milestone, epic, blockers, iteration,
        # kind, status, agent, labels, updated, prs, type}). `epic` is the label; `type` the issue type.
        self.items = []
        for n, r, s, *more in rows:
            more = more[0] if more else {}
            self.items.append({"id": f"I{n}", "number": n, "rank": r, "state": s,
                               "milestone": more.get("milestone"), "epic": more.get("epic", False),
                               "blockers": more.get("blockers", []), "iteration": more.get("iteration"),
                               "kind": more.get("kind"), "status": more.get("status"), "agent": more.get("agent"),
                               "labels": list(more.get("labels", [])), "updated": more.get("updated"),
                               "prs": more.get("prs", []), "type": more.get("type")})
        # prs: (number, author, status, labels, base, head) pull request items, kept apart from the issues.
        self.prs = [{"id": f"I{n}", "number": n, "author": a, "status": st, "agent": None, "labels": list(ls),
                     "base": b, "head": h, "state": "OPEN"} for n, a, st, ls, b, h in prs]
        self.statuses = {f"s{k}": name for k, name in enumerate(statuses)}
        self.agent_field = agent_field
        self.comments = []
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
                    {"id": "F4", "name": schedule.STATUS,
                     "options": [{"id": i, "name": name} for i, name in self.statuses.items()]},
                    *([{"id": "F5", "name": schedule.AGENT}] if self.agent_field else []),
                    {}]}}]}}}
        if "items(first" in query and "on PullRequest" in query:
            return {"node": {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
                {"id": p["id"], "status": {"name": p["status"]} if p["status"] else None,
                 "agent": {"text": p["agent"]} if p["agent"] else None,
                 "content": {"id": f"C{p['number']}", "number": p["number"], "title": f"PR {p['number']}",
                             "state": p["state"], "url": f"p/{p['number']}", "createdAt": "2027-01-01T00:00:00Z",
                             "updatedAt": None, "mergeable": "MERGEABLE", "baseRefName": p["base"],
                             "headRefName": p["head"], "author": {"login": p["author"]},
                             "labels": {"nodes": [{"name": l} for l in p["labels"]]},
                             "commits": {"nodes": [{"commit": {"committedDate": "2027-01-01T00:00:00Z"}}]}}}
                for p in self.prs]}}}
        if "items(first" in query:
            by_number = {i["number"]: i for i in self.items}
            by_id = {it["id"]: it for it in self.iterations}

            def iteration(i):
                it = by_id.get(i["iteration"])
                return {"title": it["title"], "iterationId": it["id"], "startDate": it["startDate"]} if it else {}

            return {"node": {"items": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": [
                {"id": i["id"], "rank": None if i["rank"] is None else {"number": float(i["rank"])},
                 "iteration": iteration(i), "kind": {"name": i["kind"]} if i["kind"] else None,
                 "status": {"name": i["status"]} if i["status"] else None,
                 "agent": {"text": i["agent"]} if i["agent"] and self.agent_field else None,
                 "content": {"id": f"C{i['number']}", "number": i["number"], "title": f"Issue {i['number']}",
                             "state": i["state"], "url": f"u/{i['number']}", "updatedAt": i["updated"],
                             "issueType": {"name": i["type"]} if i["type"] else None,
                             "milestone": {"title": i["milestone"]} if i["milestone"] else None,
                             "labels": {"nodes": [{"name": l} for l in
                                                  (["epic"] if i["epic"] else ["bug"]) + i["labels"]]},
                             "closedByPullRequestsReferences": {"nodes": [
                                 {"number": n, "state": st, "updatedAt": t} for n, st, t in i["prs"]]},
                             "blockedBy": {"nodes": [
                                 {"number": b, "state": by_number[b]["state"] if b in by_number else "OPEN",
                                  "repository": {"nameWithOwner": f"{schedule.OWNER}/{schedule.REPO}"}}
                                 for b in i["blockers"]]}}} for i in self.items]}}}
        if "label(name" in query:
            return {"repository": {"label": {"id": f"L:{v['l']}"} if v["l"].startswith("status:") else None}}
        if "repository(" in query:
            return {"repository": {"issue": {"id": f"C{v['n']}"}}}
        self.writes += 1
        if "createProjectV2Field" in query:
            assert "dataType: TEXT" in query and v["n"] == schedule.AGENT
            self.agent_field = True
            return {}
        if "LabelsToLabelable" in query or "LabelsFromLabelable" in query:
            item = self.by_content(v["s"])
            names = [l[2:] for l in re.findall(r'"([^"]*)"', query.split("labelIds:")[1])]
            if "addLabels" in query:
                item["labels"] += [n for n in names if n not in item["labels"]]
            else:
                assert all(n in item["labels"] for n in names), (names, item["labels"])
                item["labels"] = [l for l in item["labels"] if l not in names]
            return {}
        if "addComment" in query:
            self.comments.append((self.by_content(v["s"])["number"], v["b"]))
            return {}
        if "clearProjectV2ItemFieldValue" in query:
            assert v["f"] == "F5"
            next(i for i in self.items + self.prs if i["id"] == v["i"])["agent"] = None
            return {}
        if "addProjectV2ItemById" in query:
            n = int(v["c"][1:])
            self.items.append({"id": f"I{n}", "number": n, "rank": None, "state": "OPEN", "milestone": None,
                               "epic": False, "blockers": [], "iteration": None, "kind": None, "status": "Todo",
                               "agent": None, "labels": [], "updated": None, "prs": [], "type": None})
            return {"addProjectV2ItemById": {"item": {"id": f"I{n}"}}}
        if "updateProjectV2ItemPosition" in query:
            item = next(i for i in self.items if i["id"] == v["i"])
            self.items.remove(item)
            at = 0 if "a" not in v else self.items.index(next(i for i in self.items if i["id"] == v["a"])) + 1
            self.items.insert(at, item)
            return {}
        if "updateProjectV2ItemFieldValue" in query:
            item = next(i for i in self.items + self.prs if i["id"] == v["i"])
            if v["f"] == "F1":
                item["rank"] = v["v"]
            elif v["f"] == "F3":
                item["kind"] = v["o"][1:]
            elif v["f"] == "F4":
                item["status"] = self.statuses[v["o"]]
            elif v["f"] == "F5":
                assert self.agent_field
                item["agent"] = v["v"]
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

    def by_content(self, content):
        return next(i for i in self.items + self.prs if f"C{i['number']}" == content)

    def item(self, number):
        return next(i for i in self.items if i["number"] == number)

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

    # ---- Issue types

    def test_an_epic_is_read_from_the_issue_type_then_the_label(self):
        fake, proj = self.use([(1, 10, "OPEN", {"type": "Epic"}), (2, 20, "OPEN", {"epic": True}),
                               (3, 30, "OPEN", {"epic": True, "type": "Task"}), (4, 40, "OPEN", {"type": "Task"})])
        self.assertEqual({r["number"]: r["epic"] for r in schedule.scheduled(proj)},
                         {1: True, 2: True, 3: False, 4: False})

    def test_next_skips_upstream_reports_and_logs(self):
        fake, proj = self.use([(1, 10, "OPEN", {"type": "Upstream report", "labels": ["upstream-julia"]}),
                               (2, 20, "OPEN", {"labels": ["upstream-rattle"]}),
                               (3, 30, "OPEN", {"type": "Log"}),
                               (4, 40, "OPEN", {"type": "Task"})])
        self.assertEqual(schedule.next_item(schedule.scheduled(proj))["number"], 4)

    # ---- The work queue

    def test_status_options_are_read_by_name_and_todo_is_backlog(self):
        fake, proj = self.use([(1, 10, "OPEN")])
        self.assertEqual(set(proj["statuses"]), {"backlog", "progress", "done"})
        self.assertTrue(schedule.labels_mark_claims(proj))
        fake, proj = self.use([(1, 10, "OPEN")], statuses=("Todo",) + FakeProject.QUEUE)
        self.assertEqual(proj["statuses"]["backlog"], "s1")  # Backlog, not Todo
        self.assertFalse(schedule.labels_mark_claims(proj))
        self.assertEqual(schedule.queue_state("IN PROGRESS"), "progress")
        self.assertIsNone(schedule.queue_state("Blocked"))

    def test_next_skips_claims_and_takes_ready_once_it_exists(self):
        rows = [(1, 10, "OPEN", {"labels": ["status:in-progress"]}), (2, 20, "OPEN", {"status": "In Progress"}),
                (3, 30, "OPEN", {"status": "Todo"}), (4, 40, "OPEN", {"status": "Ready", "labels": ["decision"]}),
                (5, 50, "OPEN", {"status": "Ready", "kind": "Meta"}), (6, 60, "OPEN", {"status": "Ready"})]
        fake, proj = self.use(rows)
        self.assertEqual(schedule.next_item(schedule.scheduled(proj))["number"], 3)
        ready = schedule.scheduled(proj)
        self.assertEqual(schedule.next_item(ready, ready=True)["number"], 5)
        self.assertEqual(schedule.next_item(ready, "Feature", ready=True), None)
        self.assertEqual(schedule.next_item(ready, "Meta", ready=True)["number"], 5)

    def claim(self, proj, number, agent="a469d9", **more):
        with contextlib.redirect_stderr(io.StringIO()) as said:
            body = schedule.claim(proj, number, agent, f"crutcher/{agent}/work", session="https://s/1", **more)
        return body, said.getvalue()

    def test_claim_review_release_with_todays_options(self):
        fake, proj = self.use([(7, 10, "OPEN", {"status": "Todo"})])
        body, warned = self.claim(proj, 7, layers="1: the field; 2: the command")
        item = fake.item(7)
        self.assertEqual((item["status"], item["agent"], item["labels"]), ("In Progress", "a469d9", ["status:in-progress"]))
        self.assertEqual(fake.comments, [(7, body)])
        for part in ("`a469d9`", "https://s/1", "`crutcher/a469d9/work`", "1: the field; 2: the command"):
            self.assertIn(part, body)
        self.assertEqual(warned, "")  # no Ready option to be missing
        # No In review option yet: the label says it.
        schedule.review(proj, 7)
        self.assertEqual((item["status"], item["labels"]), ("In Progress", ["status:ready-for-review"]))
        schedule.release(proj, 7, reason="Superseded.")
        self.assertEqual((item["status"], item["agent"], item["labels"]), ("Todo", None, []))
        self.assertIn("Superseded.", fake.comments[-1][1])
        self.assertIn("`a469d9`", fake.comments[-1][1])

    def test_claim_review_release_with_the_queue_options(self):
        fake, proj = self.use([(7, 10, "OPEN", {"status": "Ready"}), (8, 20, "OPEN", {"status": "Backlog", "blockers": [7]})],
                              statuses=FakeProject.QUEUE)
        self.claim(proj, 7)
        item = fake.item(7)
        self.assertEqual((item["status"], item["agent"], item["labels"]), ("In progress", "a469d9", []))
        schedule.review(proj, 7)
        self.assertEqual((item["status"], item["labels"]), ("In review", []))
        schedule.release(proj, 7)
        self.assertEqual((item["status"], item["agent"]), ("Ready", None))
        # Claiming a Backlog item that is blocked goes ahead, with warnings.
        _, warned = self.claim(proj, 8)
        self.assertIn("isn't Ready", warned)
        self.assertIn("blocked by #7", warned)

    def test_with_the_queue_options_claim_and_review_remove_the_old_labels(self):
        fake, proj = self.use([(7, 10, "OPEN", {"status": "Ready", "labels": ["status:ready-for-review"]}),
                               (8, 20, "OPEN", {"status": "Ready", "labels": ["status:in-progress"]})],
                              statuses=FakeProject.QUEUE)
        self.claim(proj, 7, force=True)
        self.assertEqual(fake.item(7)["labels"], [])
        schedule.review(proj, 8)
        self.assertEqual((fake.item(8)["status"], fake.item(8)["labels"]), ("In review", []))

    def test_done_is_never_set_on_an_open_issue(self):
        fake, proj = self.use([(7, 10, "OPEN", {"status": "Ready"})], statuses=FakeProject.QUEUE)
        with self.assertRaises(SystemExit):
            schedule.set_status(proj, "I7", "done")
        self.assertEqual(fake.item(7)["status"], "Ready")
        schedule.set_status(proj, "I7", "done", closed=True)  # for a closed issue only
        self.assertEqual(fake.item(7)["status"], "Done")

    def test_status_names_match_whatever_their_case(self):
        fake, proj = self.use([(1, 10, "OPEN")], statuses=("Backlog", "Ready", "In Progress", "In Review", "Done"))
        self.assertEqual(set(proj["statuses"]), {"backlog", "ready", "progress", "review", "done"})
        self.assertFalse(schedule.labels_mark_claims(proj))
        self.claim(proj, 1)
        self.assertEqual(fake.item(1)["status"], "In Progress")
        schedule.review(proj, 1)
        self.assertEqual(fake.item(1)["status"], "In Review")

    def test_claim_refuses_a_held_item_and_a_missing_session_or_field(self):
        fake, proj = self.use([(7, 10, "OPEN", {"status": "In Progress", "agent": "bbbbbb"}),
                               (8, 20, "OPEN", {"labels": ["status:in-progress"]}), (9, 30, "CLOSED")])
        with self.assertRaises(SystemExit):
            self.claim(proj, 7)
        with self.assertRaises(SystemExit):
            self.claim(proj, 8)
        with self.assertRaises(SystemExit):
            self.claim(proj, 9)
        self.assertEqual(fake.comments, [])
        self.claim(proj, 7, agent="bbbbbb")  # its own claim, again
        self.claim(proj, 8, force=True)
        self.assertEqual(fake.item(8)["agent"], "a469d9")
        saved = schedule.os.environ.pop("CLAUDE_SESSION_URL", None)
        try:
            with self.assertRaises(SystemExit):
                schedule.claim(proj, 7, "bbbbbb", "b")
            schedule.os.environ["CLAUDE_SESSION_URL"] = "https://s/env"
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertIn("https://s/env", schedule.claim(proj, 7, "bbbbbb", "b"))
        finally:
            schedule.os.environ.pop("CLAUDE_SESSION_URL", None)
            if saved is not None:
                schedule.os.environ["CLAUDE_SESSION_URL"] = saved
        fake, proj = self.use([(7, 10, "OPEN")], agent_field=False)
        with self.assertRaises(SystemExit):
            self.claim(proj, 7)

    def test_setup_creates_the_agent_field_once_and_names_the_status_options(self):
        fake, _ = self.use([(7, 10, "OPEN")], agent_field=False)
        lines = schedule.setup()
        self.assertIn("field 'Agent': created", lines)
        self.assertIn("Status for backlog: 'Todo'", lines)
        self.assertIn("Status for ready: missing; add 'Ready' in the web UI", lines)
        self.assertTrue(fake.agent_field)
        writes = fake.writes
        self.assertIn("field 'Agent': present", schedule.setup())
        self.assertEqual(fake.writes, writes)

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

    KIND = {"id": "k", "name": "Kind", "options": [{"id": "a", "name": "Feature"}, {"id": "b", "name": "Meta"},
                                                   {"id": "c", "name": "Introspection"}]}
    STATUS = {"id": "s", "name": "Status", "options": [{"id": "t", "name": "Todo"}, {"id": "p", "name": "In Progress"},
                                                       {"id": "d", "name": "Done"}]}
    AGENT = {"id": "g", "name": "Agent"}

    def fields(self, *nodes):
        return [{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [
            {"id": "r", "name": "Rank"}, {"id": "i", "name": "Iteration"}, *nodes]}}]

    def test_all_resolve(self):
        self.projects(self.fields(self.KIND, self.STATUS, self.AGENT))
        self.assertEqual(schedule.check(), [])
        # The queue's own option names resolve too, in any case.
        self.projects(self.fields(self.KIND, self.AGENT, {"id": "s", "name": "Status", "options": [
            {"id": "b", "name": "BACKLOG"}, {"id": "r", "name": "Ready"}, {"id": "p", "name": "In progress"},
            {"id": "v", "name": "In review"}, {"id": "d", "name": "Done"}]}))
        self.assertEqual(schedule.check(), [])

    def test_a_missing_status_option_or_agent_field(self):
        self.projects(self.fields(self.KIND, {"id": "s", "name": "Status", "options": [{"id": "t", "name": "Todo"}]}))
        self.assertEqual(schedule.check(), [f"field 'Agent' of project {schedule.TITLE!r}",
                                            "option 'in progress' of field 'Status'", "option 'done' of field 'Status'"])

    def test_a_missing_kind_option(self):
        self.projects(self.fields({"id": "k", "name": "Kind", "options": [{"id": "a", "name": "Feature"},
                                                                          {"id": "b", "name": "Meta"}]},
                                  self.STATUS, self.AGENT))
        self.assertEqual(schedule.check(), ["option 'Introspection' of field 'Kind'"])

    def test_a_renamed_project_is_missing(self):
        self.projects([{"id": "P", "title": "Old schedule", "fields": {"nodes": []}}])
        self.assertEqual(schedule.check(), [f"project {schedule.TITLE!r} of {schedule.OWNER}"])

    def test_a_missing_field(self):
        self.projects([{"id": "P", "title": schedule.TITLE, "fields": {"nodes": [{"id": "r", "name": "Rank"}]}}])
        self.assertEqual(schedule.check(), [f"field {name!r} of project {schedule.TITLE!r}"
                                            for name in ("Iteration", "Kind", "Status", "Agent")])

    def test_a_missing_repository(self):
        schedule.subprocess.run = lambda *a, **k: subprocess_result(1, "", "GraphQL: Could not resolve to a Repository")
        self.projects(self.fields(self.KIND, self.STATUS, self.AGENT))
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
        self.assertEqual(found, {k: [] for k in schedule.AUDIT_NAMES})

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

    def test_stale_claims_by_status_count_pr_activity(self):
        old, new = "2027-01-07T00:00:00Z", "2027-01-09T12:00:00Z"
        rows = [self.row(1, queue="progress", updated=old, prs=[]),
                self.row(2, queue="progress", updated=old, prs=[{"number": 9, "state": "OPEN", "updated": new}]),
                self.row(3, queue="review", updated=old, prs=[]),
                self.row(4, queue="backlog", updated=old)]
        found = schedule.audit(rows, [self.issue(n, [], old) for n in (1, 2, 3, 4)], self.NOW)
        self.assertEqual(found["stale"], [1])  # #3 waits on review, not on its agent

    def test_queue_checks(self):
        pr = lambda state: [{"number": 90, "state": state, "updated": None}]
        rows = [self.row(1, queue="ready", blockers=[2]), self.row(2, queue="ready", labels=["decision"]),
                self.row(3, queue="ready"),
                self.row(4, queue="review", prs=pr("MERGED")), self.row(5, queue="review", prs=pr("OPEN")),
                self.row(6, queue="progress", labels=["status:ready-for-review"], prs=[]),
                self.row(7, queue="done"),
                self.row(8, state="CLOSED", queue="progress"), self.row(9, state="CLOSED", queue="done"),
                self.row(10, state="CLOSED", queue=None)]
        found = schedule.audit(rows, [], self.NOW)
        self.assertEqual(found["ready_blocked"], [1, 2])
        self.assertEqual(found["review_no_pr"], [4, 6])
        self.assertEqual(found["open_done"], [7])
        self.assertEqual(found["closed_not_done"], [8, 10])
        # A closed issue is in none of the open issues' checks.
        self.assertNotIn(8, found["no_kind"] + [a for a, _ in found["conflicts"]])


class MigrateTest(unittest.TestCase):
    """`migrate-status`: claims move from the `status:*` labels onto Status, and the top qualifying
    items become Ready."""

    PLANNED = {"body": "## Layers\n1. the first\n2. the second", "subs": 0, "parent": None, "comments": []}

    def setUp(self):
        self.saved = schedule.graphql

    def tearDown(self):
        schedule.graphql = self.saved

    def use(self, rows):
        schedule.graphql = fake = FakeProject(rows, statuses=("Backlog", "Ready", "In Progress", "In Review", "Done"))
        proj = schedule.project()
        return fake, proj, schedule.items(proj)

    def ok(self, **more):
        """An item that qualifies for Ready."""
        d = {"status": "Backlog", "type": "Task", "kind": "Feature", "milestone": "M9"}
        d.update(more)
        return d

    def test_claim_ref_reads_the_latest_claim_unless_released(self):
        own = "**Claimed** by agent `a469d9`: https://claude.ai/code/session_01CPMi\n- Branch: `b`"
        by_hand = "**Claimed by an agent** of session 0b12cd (the coordinator): https://claude.ai/code/session_01X."
        self.assertEqual(schedule.claim_ref([own]), "a469d9")
        self.assertEqual(schedule.claim_ref([own, "a note", by_hand]), "0b12cd")
        self.assertIsNone(schedule.claim_ref([own, "**Released**: the claim is given back."]))
        self.assertIsNone(schedule.claim_ref(["**Claimed** by https://claude.ai/code/session_01CPMi"]))
        self.assertIsNone(schedule.claim_ref(["I claimed this, agent `a469d9`"]))  # not a claim comment
        self.assertIsNone(schedule.claim_ref([]))

    def test_has_plan_and_is_layer(self):
        row = {"kind": "Meta"}
        self.assertTrue(schedule.has_plan(row, self.PLANNED))
        self.assertTrue(schedule.has_plan(row, {"body": "- [ ] a\n- [x] b"}))
        self.assertTrue(schedule.has_plan(row, {"body": "", "comments": ["**Layer 1 (#5):** the checks"]}))
        self.assertTrue(schedule.has_plan(row, {"body": "", "subs": 2}))
        self.assertFalse(schedule.has_plan(row, {"body": "Task 10 of docs/design/parametric.md"}))
        self.assertTrue(schedule.has_plan({"kind": "Feature"}, {"body": "Task 10 of docs/design/parametric.md"}))
        self.assertFalse(schedule.has_plan({"kind": "Feature"}, {"body": "Do the thing."}))
        epic = {"number": 1, "state": "OPEN", "type": "Epic", "labels": []}
        self.assertFalse(schedule.is_layer({"parent": epic}))
        self.assertFalse(schedule.is_layer({"parent": dict(epic, type=None, labels=["epic"])}))
        self.assertTrue(schedule.is_layer({"parent": dict(epic, type="Task")}))
        self.assertFalse(schedule.is_layer({"parent": dict(epic, type="Task", state="CLOSED")}))
        self.assertFalse(schedule.is_layer({"parent": None}))

    def test_labels_become_status_and_closed_become_done(self):
        fake, proj, rows = self.use([
            (1, 10, "OPEN", {"status": "Backlog", "labels": ["status:in-progress"]}),
            (2, 20, "OPEN", {"status": "In Progress", "agent": "aaaaaa", "labels": ["status:in-progress"]}),
            (3, 30, "OPEN", {"status": "Backlog", "labels": ["status:ready-for-review", "status:in-progress"]}),
            (4, 40, "OPEN", {"status": "Backlog", "labels": ["status:in-progress"]}),
            (5, 50, "CLOSED", {"status": "In Progress", "labels": ["status:in-progress"]}),
            (6, 60, "CLOSED", {"status": "Done"}),
            (7, 70, "OPEN", {"status": None})])
        details = {1: {"comments": ["**Claimed** by agent `0b12cd`: https://s"]}, 4: {"comments": []}}
        labelled = [{"number": 9, "issue": "C9", "state": "CLOSED", "labels": ["status:ready-for-review"]},
                    {"number": 11, "issue": "C11", "state": "OPEN", "labels": ["status:in-progress"]},
                    {"number": 1, "issue": "C1", "state": "OPEN", "labels": ["status:in-progress"]}]
        plan = schedule.plan_migration(rows, labelled, details)
        got = {c["number"]: (c["status"], c["agent"], c["remove"]) for c in plan["changes"]}
        self.assertEqual(got, {
            1: ("progress", "0b12cd", ["status:in-progress"]),
            2: (None, None, ["status:in-progress"]),  # its Status and Agent stand
            3: ("review", None, ["status:in-progress", "status:ready-for-review"]),
            4: ("progress", None, ["status:in-progress"]),
            5: ("done", None, ["status:in-progress"]),
            7: ("backlog", None, []),
            9: (None, None, ["status:ready-for-review"])})  # outside the project: only its labels
        self.assertEqual((plan["no_agent"], plan["outside"], plan["ready"]), ([4], [11], []))
        plan["changes"] = [c for c in plan["changes"] if c["item"]]  # the fake holds project issues only
        with contextlib.redirect_stdout(io.StringIO()) as out:
            schedule.migrate_status(proj, rows, plan)
        self.assertEqual(fake.writes, 0)  # a dry run
        self.assertIn("#1: Status Backlog -> In Progress; Agent 0b12cd; remove status:in-progress", out.getvalue())
        with contextlib.redirect_stdout(io.StringIO()):
            schedule.migrate_status(proj, rows, plan, apply=True)
        self.assertEqual([(i["number"], i["status"], i["agent"], i["labels"]) for i in fake.items], [
            (1, "In Progress", "0b12cd", []), (2, "In Progress", "aaaaaa", []), (3, "In Review", None, []),
            (4, "In Progress", None, []), (5, "Done", None, []), (6, "Done", None, []), (7, "Backlog", None, [])])
        # Again, it changes nothing.
        again = schedule.plan_migration(schedule.items(proj), [], details)
        self.assertEqual(again["changes"], [])

    def test_ready_takes_the_top_items_that_clearly_qualify(self):
        epic = {"number": 1, "state": "OPEN", "type": "Epic", "labels": []}
        task = dict(epic, number=2, type="Task")
        rows = [(1, 10, "OPEN", self.ok(type="Epic")),
                (2, 20, "OPEN", self.ok()),                                   # Ready
                (3, 30, "OPEN", self.ok()),                                   # an epic's task: Ready
                (4, 40, "OPEN", self.ok()),                                   # a layer of #2
                (5, 50, "OPEN", self.ok(blockers=[2])),
                (6, 60, "OPEN", self.ok(labels=["decision"])),
                (7, 70, "OPEN", self.ok(type="RFC")),
                (8, 80, "OPEN", self.ok(milestone=None)),
                (9, 90, "OPEN", self.ok(kind=None)),
                (10, 100, "OPEN", self.ok()),                                 # no plan
                (11, 110, "OPEN", self.ok()),                                 # claimed by a comment
                (12, 120, "OPEN", self.ok(status="In Progress")),
                (13, 130, "OPEN", self.ok(type="Bug")),                       # Ready
                (14, 140, "OPEN", self.ok(type="Enhancement")),               # past the limit
                (15, 150, "OPEN", self.ok(status="Ready"))]                   # already Ready: counts
        fake, proj, rows = self.use(rows)
        details = {n: self.PLANNED for n in range(1, 16)}
        details[3] = dict(self.PLANNED, parent=epic)
        details[4] = dict(self.PLANNED, parent=task)
        details[10] = {"body": "Do the thing.", "comments": []}
        details[11] = dict(self.PLANNED, comments=["**Claimed** by agent `0b12cd`: https://s"])
        plan = schedule.plan_migration(rows, [], details, limit=4)
        self.assertEqual(plan["ready"], [2, 3, 13])
        self.assertEqual(plan["comment_claims"], [11])
        self.assertEqual({c["number"]: c["status"] for c in plan["changes"]}, {2: "ready", 3: "ready", 13: "ready"})


class HandoffTest(unittest.TestCase):
    """Handoff and Float (FLOW.md): work by others, parked outside the queue."""

    STATUSES = ("Backlog", "Ready", "In Progress", "In Review", "Done", "Handoff", "Float")

    def setUp(self):
        self.saved = schedule.graphql

    def tearDown(self):
        schedule.graphql = self.saved

    def use(self, rows, prs=()):
        schedule.graphql = fake = FakeProject(rows, statuses=self.STATUSES, prs=prs)
        return fake, schedule.project()

    def claim(self, proj, number):
        with contextlib.redirect_stderr(io.StringIO()) as said:
            body = schedule.claim(proj, number, "a469d9", "crutcher/a469d9/w", session="https://s/1")
        return body, said.getvalue()

    def test_parked_and_floating(self):
        self.assertEqual(schedule.parked({"queue": "handoff", "labels": []}), "handoff")
        self.assertEqual(schedule.parked({"queue": "float", "labels": []}), "float")
        self.assertEqual(schedule.parked({"queue": None, "labels": ["float", "handoff"]}), "handoff")
        self.assertEqual(schedule.parked({"queue": None, "labels": ["float"]}), "float")
        self.assertIsNone(schedule.parked({"queue": "backlog", "labels": ["handoff"]}))  # triaged to Backlog
        self.assertIsNone(schedule.parked({"queue": "ready", "labels": ["handoff"]}))  # triaged
        self.assertTrue(schedule.floating({"queue": "progress", "labels": ["float"]}))  # claimed, still Float
        self.assertFalse(schedule.floating({"queue": "progress", "labels": ["float", "handoff"]}))
        self.assertEqual(set(self.use([(1, 10, "OPEN")])[1]["statuses"]),
                         {"backlog", "ready", "progress", "review", "done", "handoff", "float"})

    def test_next_never_takes_handoff_or_float(self):
        fake, proj = self.use([(1, 10, "OPEN", {"status": "Handoff"}), (2, 20, "OPEN", {"status": "Float"}),
                               (3, 30, "OPEN", {"status": "Ready", "labels": ["float"]}),
                               (4, 40, "OPEN", {"status": "Ready", "labels": ["handoff"]})])
        rows = schedule.scheduled(proj)
        self.assertEqual(schedule.next_item(rows, ready=True)["number"], 4)  # a triaged Handoff item
        self.assertEqual(schedule.next_item(rows)["number"], 4)

    def test_claim_on_another_authors_pr_needs_handoff_or_float(self):
        prs = [(50, "napes", "Backlog", [], "main", "a"), (51, "napes", "Handoff", [], "main", "b"),
               (52, "napes", "Float", ["float"], "main", "c"), (53, "crutcher", "Backlog", [], "main", "d"),
               (54, "crutcher", "Handoff", ["handoff"], "main", "e")]
        fake, proj = self.use([(1, 10, "OPEN")], prs=prs)
        with self.assertRaises(SystemExit):
            self.claim(proj, 50)
        _, warned = self.claim(proj, 51)
        self.assertEqual(warned, "")
        body, warned = self.claim(proj, 52)
        self.assertIn("never merge", warned)
        self.assertIn("Float", body)
        self.claim(proj, 53)  # the same account's PR
        self.claim(proj, 54)  # the same account's, handed off: a normal Handoff item
        self.assertEqual([(p["number"], p["status"]) for p in fake.prs],
                         [(50, "Backlog"), (51, "In Progress"), (52, "In Progress"), (53, "In Progress"),
                          (54, "In Progress")])
        # Released, a Float PR goes back to Float, never to Ready.
        schedule.release(proj, 52)
        schedule.release(proj, 51)
        self.assertEqual((fake.prs[2]["status"], fake.prs[1]["status"]), ("Float", "Ready"))

    def test_migration_maps_the_labels_only_onto_an_empty_status(self):
        planned = {"body": "## Layers\n1. one", "subs": 0, "parent": None, "comments": []}
        fake, proj = self.use([(1, 10, "OPEN", {"status": "Backlog", "labels": ["handoff"], "type": "Task",
                                                "kind": "Feature", "milestone": "M9"}),  # triaged: stays in Backlog
                               (2, 20, "OPEN", {"status": None, "labels": ["float"]}),
                               (3, 30, "OPEN", {"status": "Ready", "labels": ["handoff"]})],
                              prs=[(60, "napes", None, ["handoff"], "main", "x"),
                                   (61, "napes", "Backlog", ["handoff"], "main", "y")])
        rows = schedule.items(proj) + schedule.project_prs(proj)
        plan = schedule.plan_migration(rows, [], {1: planned}, options=set(proj["statuses"]))
        self.assertEqual({c["number"]: c["status"] for c in plan["changes"]}, {2: "float", 60: "handoff"})
        self.assertEqual(plan["ready"], [])  # a handed-off item in Backlog isn't made Ready either
        # Without the options, an item with no Status gets Backlog.
        plan = schedule.plan_migration(rows, [], {1: planned}, options={"backlog", "ready", "progress", "review", "done"})
        self.assertEqual({c["number"]: c["status"] for c in plan["changes"]}, {2: "backlog", 60: "backlog"})
        self.assertEqual(plan["ready"], [])

    def pr(self, n, base, head, **more):
        r = {"number": n, "title": f"PR {n}", "url": f"p/{n}", "state": "OPEN", "base": base, "head": head,
             "author": "napes", "labels": [], "queue": None}
        r.update(more)
        return r

    def test_stacks_follow_base_branches_to_main(self):
        prs = [self.pr(3, "b", "c"), self.pr(1, "main", "a"), self.pr(2, "a", "b"), self.pr(9, "rfc/base", "rfc/9"),
               self.pr(7, "main", "z")]
        stacks = schedule.stacks_of(prs, {2, 9})
        self.assertEqual([(s["base"], s["main"], [p["number"] for p in s["prs"]]) for s in stacks],
                         [("main", True, [1, 2, 3]), ("rfc/base", False, [9])])
        # A cycle of bases doesn't loop.
        self.assertEqual(len(schedule.stacks_of([self.pr(4, "q", "p"), self.pr(5, "p", "q")], {4})), 1)

    def test_parked_work_merges_the_project_and_the_repository(self):
        project = [dict(self.pr(2, "a", "b", queue="float"), item="I2")]
        every = [self.pr(1, "main", "a", labels=["handoff"]), self.pr(2, "a", "b"), self.pr(8, "main", "k")]
        issues = [{"number": 5, "state": "OPEN", "queue": "handoff", "labels": [], "title": "t", "url": "u"},
                  {"number": 6, "state": "OPEN", "queue": "ready", "labels": [], "title": "t", "url": "u"}]
        work = schedule.parked_work(issues, project, every)
        self.assertEqual([(p["number"], p["parked"], bool(p.get("item"))) for p in work["prs"]],
                         [(1, "handoff", False), (2, "float", True)])
        self.assertEqual([r["number"] for r in work["issues"]], [5])
        self.assertEqual([[p["number"] for p in s["prs"]] for s in work["stacks"]], [[1, 2]])
        with contextlib.redirect_stdout(io.StringIO()) as out:
            schedule.show_parked(work, schedule.datetime.datetime(2027, 1, 3, tzinfo=schedule.datetime.timezone.utc))
        self.assertIn("(not in the project)", out.getvalue())

    def test_audit_flags_float_and_unhanded_prs(self):
        now = schedule.datetime.datetime(2027, 1, 20, tzinfo=schedule.datetime.timezone.utc)
        old, recent, main = "2027-01-05T00:00:00Z", "2027-01-18T00:00:00Z", "2027-01-19T00:00:00Z"
        prs = [self.pr(1, "main", "a", queue="progress"),                               # flagged
               self.pr(2, "main", "b", queue="progress", labels=["handoff"]),
               self.pr(3, "main", "c", queue="progress", author="crutcher"),
               self.pr(4, "main", "d", queue="float", labels=["mergeable"], head_at=recent),  # mergeable
               self.pr(5, "main", "e", queue="float", head_at=old),                     # stale
               self.pr(6, "main", "f", queue="progress", labels=["float"], head_at=recent),
               self.pr(7, "main", "g", queue="float", head_at=old, state="MERGED")]
        found = schedule.audit([], [], now, prs=prs, main_at=main)
        self.assertEqual((found["pr_no_handoff"], found["float_mergeable"], found["float_stale"]), ([1], [4], [5]))
        self.assertEqual(schedule.audit([], [], now, prs=prs, main_at=old)["float_stale"], [])  # main hasn't moved
