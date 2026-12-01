---
name: wait-for
description: Waits until another T3 session finishes, a JIRA ticket reaches a status, or a PR merges or closes, then carries on with what the user asked to do next. The session shows as running the whole time. It never links the awaited PR to this thread, so its merge doesn't settle this thread. Use when the user runs /wait-for, or says "wait for PR N to merge, then …", "when PROJ-14 is in test, …", "wait until that session is done", or "once X is merged, rebase onto it".
argument-hint: "<PRs | TICKETs [status] | threads> [then …]"
---

# Wait for

Wait for one or more PRs, tickets or sessions, then do the follow-up the user gave. The session must show as running until
the wait is over: never end the turn idle while waiting, except for the off-hours pause (see
"Off-hours pause"). The script is `~/.claude-work/skills/wait-for/scripts/wait-for.sh`.

## 0. Setup

- Work out the targets and the follow-up from the request. With several targets, the wait succeeds
  once **all** of them are done and fails as soon as **any** of them fails. Each kind below handles
  several at once. With mixed kinds, wait for one kind after the other. If there's no follow-up, the
  wait ends with a report.
- **Don't let the awaited PR settle this thread.** A PR you wait on is someone else's work, not this
  thread's, even when it's your own PR from another session. So for it:
  - Never call `link_pull_request`, `link_pull_requests` or `watch_pull_request`. Linking is what
    makes T3 settle the thread when that PR merges. This overrides any general instruction to watch
    PRs you wait on.
  - If `list_thread_pull_requests` shows it already linked to this thread, and this thread didn't
    open it, `unlink_pull_request` it and say so in one line.
  - Never call `t3_thread_organize` or settle this thread when the wait ends.

  PRs this thread opens during the follow-up are linked as usual.
- Check the target once before waiting. If it's already done, skip straight to step 2.
- **Compact first**, because every wake re-reads the whole session. Skip this if the args contain
  `--compacted`, if `/wait-for` was this thread's first message, or if there's no `t3_thread_send`.
  Otherwise:
  1. Get this thread's id: `currentThreadId` from `t3_thread_list`.
  2. Use `t3_thread_send` with `mode: "queue"` to send `/compact Keep: <targets, follow-up, repo or
     worktree path, branch, PR or ticket, and anything the follow-up needs from earlier>`.
  3. Queue `/wait-for <targets> then <follow-up> --compacted` the same way.
  4. Post one line ("Compacting first, then waiting for …") and end the turn. The queued messages
     run in order.
- Post one line saying what you're waiting for and what you'll do after. Post nothing more until the
  wait ends.

## 1. Wait

**Wake rarely.** Each time a wait returns, the whole session is re-read, which is often 300k tokens
or more. The cost comes from wake-ups, not polls: the script's own polling is free. So run
`wait-for.sh` like this:
- **T3 mode** (load `t3_background_wait` with ToolSearch; use this mode if it exists): Bash with
  `run_in_background: true` and `timeout: 7200000`, then call `t3_background_wait` with its task id
  and end the turn. The thread stays working, and you're woken when the script exits. Not Monitor.
- **Otherwise:** Bash in the foreground, `timeout: 600000`, with `--max 540` for `pr`, and
  `pause 540` instead of the default pause.

On a wake that changes nothing (`TIMEOUT`, `TICK` with no ticket done), start the next wait straight
away with no chat message. On `OFF_HOURS`, do the off-hours pause.

**PRs** (URL, `owner/repo#N`, or a number in the current repo). Pass every PR in one call:
`wait-for.sh pr <pr> [<pr> …]`. On `TIMEOUT`, run it again with the same PRs. It ends with one
`MERGED <pr> <sha>` line per PR once all have merged, or with `CLOSED <pr>` as soon as one is closed
without merging.

**T3 sessions.** Resolve each thread id from the link or the name (`t3_thread_search` or
`t3_thread_list`), then call `t3_thread_wait` on each in turn, with `untilDelegatedWorkSettled: true`
and `timeoutMs: 540000`. On a timeout without `next`, run `active-hours.sh` (next to the script).
If it prints `OFF_HOURS`, do the off-hours pause. Otherwise call `t3_thread_wait` again. If it returns `next`, follow
it. When a run finishes, `t3_thread_read` its last messages. If the thread stopped to ask a
question or failed, it isn't done: that's a failure.

**JIRA tickets.** Each ticket's target is the status the user named. With none, a ticket is done
when its status category is Done. Loop:
1. `jira_get_issue` each ticket that isn't done yet, with `fields: ["status"]`.
2. Any ticket not there yet: run `wait-for.sh pause` (30 minutes), then go back to 1.

`Rejected`, or any status a ticket can't reach its target from, ends the wait as a failure.

### Off-hours pause

Checks only run in the active hours, 07:00–18:00 local time, Monday to Friday. Outside them
nothing changes, so don't spend wakes on it. Both script modes print `OFF_HOURS <resume-at>` once the active hours are
over. When you get it:
1. Call `schedule_task` (load it with ToolSearch) with `schedule: {type: "once", runAt: "<resume-at>"}`,
   `bindToCurrentThread: true`, a short `title`, and `prompt` set to
   `/wait-for <targets> then <follow-up> --compacted`.
2. Post one line ("Pausing until Monday 07:00") and end the turn. The thread stays
   idle until the resume, which starts again at step 0 and so checks the targets first.

If the user cancels the wait before the resume, `delete_scheduled_task` it. If they ask you to keep
watching tonight or over the weekend, or `schedule_task` doesn't exist, prefix every `wait-for.sh`
and `active-hours.sh` call with `ACTIVE_HOURS=always` and wait as above.

## 2. After the wait

- **Succeeded:** send a `PushNotification` under 200 characters, e.g.
  `PR #7431 merged; rebasing PROJ-160 onto it now`. Then do the follow-up as if the user had just
  asked for it, using the right skill (e.g. `/fix-conflicts` for "rebase onto it").
- **Failed** (PR closed without merging, ticket rejected, session stuck): notify, and don't do the
  follow-up. Say which target failed, what's still pending, and stop.
- No follow-up: notify and report in one line.
