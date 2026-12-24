# Planning: the plan, the queue and the dashboard

The policy for Verne's plan, decided on #1327 (2026-12-24). The plan itself never lives in this
repository. It lives in GitHub issues and the "Verne schedule" project
(https://github.com/users/crutcher/projects/4). This page says how they are kept; [META_CYCLE.md](META_CYCLE.md)
says when.

## Where each part of the plan lives

| Part | Where |
|---|---|
| The order of work | The project's **Rank** field, issue by issue |
| A feature's layers (one per stacked PR) | **Sub-issues** of its issue, ranked in the project like any item |
| Each issue's kind (budget share) | The project's **Kind** field: Feature, Meta or Introspection |
| What state an item is in | The project's **Status** field (below) |
| What blocks what | GitHub's blocked-by links |
| Dates | Iterations, refit from the measured close rate at each plan step |
| The history of the plan | One comment per plan step on the planning log, #1340 |
| Questions for the maintainer | Issues labelled `decision`, or asked directly |
| Reports against Julia or Rattle | Issues labelled `upstream-julia` or `upstream-rattle`: in the project, but in their own view, never in the ranked queue or the trajectory |

No plan data goes in git-tracked files or only in the dashboard's datasets. The dashboard is derived
from issues and the project, and can be rebuilt from them at any time.

## Who decides

An agent ranks and schedules (the maintainer, 2026-12-24). At each plan step it re-ranks and
re-schedules, and records the moves in the step's #1340 comment. A call that is the maintainer's
goes to a `decision` issue, or is asked directly.

## The work queue

The project is the queue agents take work from. Each item's **Status** moves:

`Backlog` → `Ready` → `In Progress` → `In Review` → `Done`

| Status | Meaning | Who sets it |
|---|---|---|
| Backlog | Filed; not yet fit to start | The *Item added* workflow; a plan step |
| Ready | Fit for an agent to start (below) | A plan step, or whoever files it if it meets the bar |
| In Progress | Claimed by one session | The agent, when it claims |
| In Review | The item's PR is up | The agent |
| Done | Closed | The *Item closed* and *Pull request merged* workflows |

**Handoff** and **Float** hold work by others outside the queue, by label and Status: see
[FLOW.md](../FLOW.md#handoff).

"Blocked" is not a Status. It is read from the blocked-by links, so the two can't disagree.

**Done is never set by hand or by a tool on an open issue.** The project's *Auto-close issue*
workflow closes an issue whose Status is set to Done, so Done follows a close and never causes
one; *Item reopened* moves a reopened issue back out of Done.

**Ready** means:
- **Scope:** one stack's worth of work, or one layer for a sub-issue. The issue says what is in and
  out, and names the crates and files.
- **Acceptance:** stated as checks, such as a test, a probe table against the reference Julia, a
  lemma's statement, or a SPEC claim. Presubmit passes.
- **Unblocked:** every blocker is closed; no open `decision` is on it; and no claimed item is
  changing its files.
- **Fields:** Kind, a milestone and a Rank place are set.

**Claiming.** Every session runs as one account, so the assignee can't tell sessions apart. To
claim, set Status to In Progress and the **Agent** field to the session's short ref, then post a
claim comment: the session URL, the branch (`crutcher/<ref>/<name>`) and the planned layers.
`tools/python/schedule.py claim N --agent REF --branch B --layers TEXT` does all three (the session URL
from `--session URL` or `$CLAUDE_SESSION_URL`), and refuses an item another session holds unless
given `--force`. When the item's PR is up, `schedule.py review N` moves it to In Review;
`schedule.py release N` gives a claim back (Agent cleared, Status Ready). `schedule.py next` picks
(below), and `schedule.py audit` lists idle claims and the other queue checks.

**Leases.** A claim with no commit or PR activity for 48 hours goes back to Ready, and its Agent field
is cleared.

**Picking.** Take the first Ready item by Rank, of a kind under its share of the 10:50:40 budget
(META_CYCLE's Pick).

**The labels before Status (history).** Until the maintainer added the Ready and In Review options
(2026-12-24), Todo stood for Backlog, the `status:in-progress` and `status:ready-for-review` labels
marked claims beside the Status, and `next` took the first unclaimed item that could start. The queue
moved onto Status that day (#1327): `tools/python/schedule.py migrate-status --apply` set each
labelled item's Status (and its Agent, from its latest claim comment), marked the top items that
met the bar Ready, and removed the labels. It is repeatable: a dry run without `--apply` lists what
it would change. `claim`, `review` and `release` now remove the labels rather than add them; the
labels stay in the repository, unused.

## Layers as sub-issues

When an issue's layers are planned, file each layer as a sub-issue of it, in order. The project's
*Auto-add sub-issues* workflow adds them. Each says what the layer does and how it is checked. The
layer's PR closes its sub-issue with `Closes #N`. The parent closes with its last layer, or by hand
when what is left moves to other issues (say where).

Small fixes inside one PR stay in that PR. A sub-issue is for a layer that is reviewed and merged
on its own.

## Domains

The trajectory console shows progress by **domain**: a part of the Julia surface (parsing, numbers,
types, dispatch, …) or of the tooling (test libraries, proof engineering, planning, …). Inside a
domain, issues are grouped by their `area:*` label.

- **The map** is one issue of type Log titled `Domain map` (#1373). Its body holds exactly one fenced
  code block with the info string `domains`: a JSON array, in the order the console lists them, of
  `{"id", "name", "group", "expected", "summary", "basis"}`. `id` is a slug (`[a-z0-9-]+`), `group` is
  `julia` or `tooling`, `expected` is an integer, and `basis` says how it was estimated.
- **One domain per issue.** Every issue, open or closed, carries exactly one `domain:<id>` label,
  and an `area:*` label. Logs and upstream reports (`upstream-julia`, `upstream-rattle`) carry none.
- **Expected size** is a domain's whole size in layers (merged stacked PRs), done and to come:
  merged work, open issues at the domain's observed layers per issue, and the surface not yet filed.
  It is re-estimated at plan steps, and the step's #1340 comment names what changed.
- **New domains** are added to the map, with their label, at a plan step. A new issue gets its
  domain and area when it is filed.

## Plan steps

The forecast changes only at a plan step. A plan step is triggered by:
- a re-rank, or layers planned for an issue (sub-issues filed);
- a batch of issues filed from a design;
- a milestone or epic that opens or closes;
- a `decision` filed or answered;
- the end of a feature-order review or a parsimony pass.

A step:
1. runs `tools/python/schedule.py audit` and fixes what it lists, and triages the Handoff items
   that `schedule.py handoff` lists ([FLOW.md](../FLOW.md#handoff));
2. re-ranks, moves Backlog items that meet the bar to Ready, and syncs the iterations;
3. posts one comment on #1340: the moves, items added and dropped, and what is now first;
4. rebuilds and uploads the dashboard.

Between plan steps the dashboard is not refreshed: it is a snapshot of the last step.
