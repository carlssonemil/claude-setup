---
name: babysit-pr
description: Babysits a PR until it is merged or closed. It resolves merge conflicts and gets CI green (fixes, commits and pushes failures the PR caused). It fixes valid Greptile and SonarQube findings, closes the invalid ones, and proposes tickets for out-of-scope ones. Once the PR is ready for review, it watches for reviewer feedback, proposes a fix and sends the user a push notification. Every push restarts the cycle. Use when the user runs /babysit-pr, or says "babysit this PR", "keep an eye on PR N", or "watch the PR and fix CI, Greptile and Sonar".
argument-hint: "[PR# | URL]"
---

# Babysit PR

A loop: **conflicts → CI → bot findings → watch for feedback**, run until the PR is merged or
closed. Every push by this skill, and any new head pushed by someone else, restarts the cycle from
step 1. Restart in place; don't re-invoke the skill.

Helper scripts are in `~/.claude-work/skills/babysit-pr/scripts/`:
- `status.sh [pr]` prints a JSON snapshot: `now` (UTC), state, draft, head, `mergeable`, `approved`, `approvals`
  (reviewers whose latest decisive review is an approval), pending and failed checks, the Greptile
  check bucket, and unresolved threads by author.
- `sonar-issues.sh [pr]` prints each Sonar project's gate, failed conditions (e.g. coverage) and open
  issues. Listing issues needs `SONAR_TOKEN`. Without it you get only the gate summary, so say once
  that a token gives full results.
- `watch.sh <pr> <head> <since> [interval] [max-seconds] [pending]` polls and prints **one** event
  line, then exits, or prints `TIMEOUT <pending>` after `max-seconds` (default 540), or
  `OFF_HOURS <resume-at>` once the active hours are over. It ignores your own activity and bots
  other than Greptile.
- `~/.claude-work/skills/wait-for/scripts/active-hours.sh` prints `ACTIVE <seconds-left>` or
  `OFF_HOURS <resume-at>` (see "Off-hours pause").

## 0. Setup (once)

- Resolve the PR from the argument or the current branch. Check out its head branch in a clean tree,
  then run `git pull --ff-only`. If the tree is dirty, ask instead.
- Commit convention: in the monorepo it's `<type>(<TICKET>): …`, with the ticket from the PR title or
  branch commits. If there's no ticket, ask once (the hook rejects NOJIRA). In backend-app it's a short
  plain message.
- **Push gate:** read `approved` from `status.sh` at the start of each cycle. If it's `false`,
  push fixes yourself. If it's `true`, a push would dismiss approvals: do the work and verify it,
  then send a push notification and wait for Emil's go before pushing.
- **Compact first**, because every wake re-reads the whole session. Skip this if the args contain
  `--compacted`, if `/babysit-pr` was this thread's first message, or if there's no `t3_thread_send`.
  Otherwise:
  1. Get this thread's id: `currentThreadId` from `t3_thread_list`.
  2. Use `t3_thread_send` with `mode: "queue"` to send `/compact Keep: <PR URL, repo or worktree
     path, branch, ticket and commit convention, open decisions and anything Emil asked for earlier>`.
  3. Queue `/babysit-pr <PR URL> --compacted` the same way.
  4. Post one line ("Compacting first, then babysitting …") and end the turn. The queued messages
     run in order.
- **Resume after the off-hours pause:** the args contain `--since <ts>`. Do the setup as usual, then
  restart from step 1. In step 4, also run pr-feedback Phase 1 for human feedback posted since
  `<ts>`, as if a `FEEDBACK` event had come in. In foreground mode, use `<ts>` as the watcher's
  first `<since>`. In T3 mode, call `watch_pull_request` again with `until: "merged"`.

## 1. Conflicts

If `mergeable` is `CONFLICTING`, resolve it yourself by following `~/.claude-work/skills/fix-conflicts/SKILL.md`:
rebase when unapproved, merge when approved, keep both sides' intent, and verify. Push **even when
approved**, because the PR can't merge until the conflict is fixed. This is the one exception to the
push gate. Use `--force-with-lease` after a rebase. If approvals were dropped, notify Emil, then
**restart**. Stop and ask only where fix-conflicts says to, i.e. when the two sides make incompatible
behaviour changes.

## 2. CI

Run `status.sh`. If checks are pending, arm the watcher (see "Waiting") and act on `CHECKS_DONE`.
A failed SonarQube check belongs to step 3, not here.

For each other failed check, diagnose it with `~/.claude-work/skills/fix-ci/SKILL.md` (steps 1–2), then:

| Bucket | Action |
|---|---|
| Ours | Fix the root cause, run the check locally, commit, push (push gate), **restart** |
| Flaky | `gh run rerun <id> --failed` once per SHA. If it fails again, treat it as ours or notify |
| Base broken, infra, PR metadata | Don't touch the code. Notify with the one-line cause and continue |

Never skip, disable or loosen a test to get green. After **3 failed fix attempts** on the same
check, stop fixing it, notify, and keep babysitting the rest.

## 3. Bot findings: Greptile and SonarQube

Wait for both checks to finish (`greptile` in `status.sh`, and checks named `SonarQube…`). If one
is absent after CI has finished, go on without it.
- **Greptile:** unresolved threads whose first author is `greptile-apps[bot]` (GraphQL query in
  `~/.claude-work/skills/pr-feedback/SKILL.md`).
- **SonarQube:** `sonar-issues.sh`, giving the open issues plus failed gate conditions. Fix a coverage
  condition by testing the new code that isn't covered, never by excluding files.

Verify each finding against the current code, as in pr-feedback, then act without asking:

| Verdict | Greptile | SonarQube (with token) |
|---|---|---|
| Valid | Fix, reply `Fixed in <sha>.`, resolve | Fix. The next analysis closes it |
| Not valid | Reply with the reason in one line, resolve | `do_transition` `falsepositive` and `add_comment` with the reason |
| Valid, out of scope | Reply "follow-up", resolve, **propose a ticket** | `do_transition` `accept` with a comment, **propose a ticket** |

- Batch all fixes into one commit. Run the touched tests and lint, then push (push gate) and **restart**.
- Sonar API calls: `curl -u "$SONAR_TOKEN:" -X POST https://sonarqube.example.com/api/issues/<action> -d issue=<key> …`.
  If one fails, or there's no token, put the issue in the notification so Emil can mark it.
- **Propose a ticket:** a title and a 2–3 line description, in Emil's tickets' language. Add it to the
  notification and the chat. Create it only when Emil says so (`/jira-create-ticket`).
- Replies are in Emil's voice: 1–2 plain sentences.

## 4. Review feedback

- **Draft:** arm the watcher. On `READY`, start this step.
- **Ready for review:** arm the watcher. On `FEEDBACK` from a human:
  1. Run pr-feedback Phase 1 for the new items (collect, verify, propose). Change nothing.
  2. Send a `PushNotification` under 200 characters, e.g.
     `PR #6886: @reviewer asked to rename useArchive; fix proposed, waiting for you`.
  3. Wait for Emil. Apply only what he approves, using pr-feedback Phase 2. Show human replies
     before posting them, and never resolve a human's thread. If that pushes, **restart**.

## 5. Ready for test

At the start of each cycle and on every `review:APPROVED` event, read `approvals` from `status.sh`.
Once it is 2 or more, move the PR's ticket (from the PR title or branch, as in Setup) to the status
**Ready for Test**, without asking. Do this once per babysit and never move the ticket back.
Skip when the PR has no ticket.

Follow the transition policy in the jira-ticket-ops skill (`/jira-ticket-ops`):
1. `jira_get_issue` the ticket. If its status is already `Ready for Test` or later (`In Testing`,
   `Ready for Production`, `Closed`), skip.
2. `jira_transition_issue` with the transition `To Test`, which leads from `PR Review` to
   `Ready for Test`. If that name isn't offered, notify Emil with the valid transitions. Don't pick
   a substitute.
3. Re-fetch the issue to check that the status is `Ready for Test`, then post the key and
   `https://jira.example.com/browse/<KEY>` in the chat.

## Waiting

The session must always show as running while you babysit: never end the turn idle between events.
There are two exceptions. One is the off-hours pause. The other is waiting for Emil's answer (push
gate, proposed feedback fix, a conflict he has to decide): then end the turn and resume watching
after his reply. Pick the mode
once, in setup: **T3 mode** if the `watch_pull_request` tool exists (load it with ToolSearch),
otherwise **foreground mode**.

**T3 mode.** Call `watch_pull_request` once with `until: "merged"`, then end the turn. T3 keeps the
thread marked as working and wakes you on failed checks, passed required checks, new comments or
reviews, and conflicts. The watch survives pushes, so don't call it again on a wake. It doesn't
always survive a compaction or a re-invocation, though: every time the skill starts (`--compacted`
included) and before every turn you end while waiting, check `list_thread_pull_requests`. If the PR
shows `watching: false`, call `watch_pull_request` again with `until: "merged"`. Without the watch,
the thread shows as idle instead of waiting, and nothing wakes you. On every wake,
run `status.sh` and turn the result into events from the table below by comparing it with the last
snapshot: `head` changed means `HEAD_CHANGED`, `isDraft` flipped means `READY` / `DRAFT`, `state` not
`OPEN` means `DONE`, and the wake itself gives the rest. Someone else's push and a draft flip don't
wake you on their own. You catch them on the next wake. Handle the events, then run
`active-hours.sh`. On `ACTIVE`, end the turn again. On `OFF_HOURS`, do the off-hours pause.
On `DONE`, call `unwatch_pull_request` before the final summary.

**Foreground mode.** Run the watcher with Bash in the foreground (not Monitor, not in the
background), `timeout: 600000`:
`~/.claude-work/skills/babysit-pr/scripts/watch.sh <pr> <head> <since> 60 540 <pending>`.
`<since>` is the UTC time (`date -u +%Y-%m-%dT%H:%M:%SZ`) when you last *started* collecting
feedback. `<pending>` is the number from the last `TIMEOUT` line, or empty after any other event.
On `TIMEOUT`, run it again straight away with no chat message. Otherwise handle the event and run
it again.

| Event | Next |
|---|---|
| `CONFLICT` | Step 1 |
| `CHECKS_DONE` | Step 2, then step 3 |
| `HEAD_CHANGED` | `git pull --ff-only`, **restart** |
| `READY` / `DRAFT` | Step 4 |
| `FEEDBACK greptile…` | Step 3 |
| `FEEDBACK <human> review:APPROVED` | Step 5. Then, if the review has no body, note that the push gate is now on and re-arm. Otherwise step 4 |
| `FEEDBACK <human>` | Step 4 |
| `TIMEOUT` | Foreground mode only: run the watcher again with the same arguments and the new `<pending>` |
| `OFF_HOURS` | Foreground mode only: the off-hours pause |
| `DONE` | Final summary (fixes by SHA, proposed tickets, open items), stop |

### Off-hours pause

Watch only in the active hours, 07:00–18:00 local time, Monday to Friday. Outside them nothing
changes on the PR, so don't spend wakes on it. On `OFF_HOURS <resume-at>`, once this wake's events are handled:
1. T3 mode: `unwatch_pull_request`, so off-hours events don't wake you.
2. Call `schedule_task` (load it with ToolSearch) with `schedule: {type: "once", runAt: "<resume-at>"}`,
   `bindToCurrentThread: true`, a short `title`, and `prompt` set to
   `/babysit-pr <PR URL> --compacted --since <since>`. `<since>` is `now` from this wake's first
   `status.sh` in T3 mode, or the watcher's `<since>` in foreground mode. Skip this if a resume is
   already scheduled.
3. Post one line ("Pausing until Monday 07:00") and end the turn.

If Emil stops the babysit before the resume, `delete_scheduled_task` it. If he asks you to keep
watching tonight or over the weekend, or `schedule_task` doesn't exist, prefix every `watch.sh` and
`active-hours.sh` call with `ACTIVE_HOURS=always` and skip the pause.

## Notifications and commits

- Use `PushNotification` only when Emil has to act or know now:
  - feedback proposed, or a ticket proposed
  - a push waiting behind the push gate
  - a conflict fix that dropped approvals
  - CI broken for reasons outside the PR
  - a fix that gave up after 3 attempts
  - a conflict that needs his call
  - Sonar issues he has to mark
  - a Ready for test transition that failed
  - the PR was merged or closed

  Don't notify about routine pushes or green CI.
- Add a new commit each time and don't amend. Before every push, run `git status` and stage only the
  files you meant to change. Use a plain `git push` (`--force-with-lease` only after a rebase).
- Each cycle, post a one-line status in the chat: what you fixed (SHA) and what you're waiting on.
