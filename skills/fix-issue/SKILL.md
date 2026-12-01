---
name: fix-issue
description: >-
  Takes a GitHub issue or a JIRA ticket from investigation to implemented
  changes. It reads the issue (including issues tracked in backend-app while the
  work happens in another repo, and JIRA tickets like PROJ-14), checks the
  issue is still open work, asks about gaps, writes a plan that avoids conflicts
  with parallel sibling issues, waits for sign-off, then implements and verifies
  without committing. Before handing over to /draft-pr it checks open PRs and
  other sessions' worktrees for merge conflicts and lets the user decide. Use when the user runs /fix-issue, or says "let's fix
  issue N", "let's fix PROJ-14", "let's look at issue N in the backend-app
  repository", or "plan it out so we don't conflict with issues X, Y".
argument-hint: "<issue-number | owner/repo#N | url | JIRA-123> [JIRA-123] [parallel: #a #b] [plan: <file>]"
---

# Fix Issue

Three phases, with one hard stop: **investigate → plan → (sign-off) → implement**. Don't edit code
before the user signs off on the plan. Don't commit or push at any point. `/draft-pr` does that.

Arguments are free text. Pick out the issue, a Jira ticket (`PROJ-123`), sibling issues being worked on
in parallel ("so we don't conflict with 32499, 32500"), and a plan or pattern file to follow
(`~/Downloads/monorepo-port/write-phase-parallel-plan.md`).

Tell the ID types apart by shape:
- **JIRA:** always a project prefix, a dash and a number: `PROJ-14`, `PROJ-123` (`[A-Z][A-Z0-9]+-\d+`),
  or a Jira `/browse/<KEY>` URL.
- **GitHub:** only a number (`42`, `#42`), `repo#42`, `owner/repo#42`, or a github.com URL.

Which ticket drives the work:
- **Only a JIRA key:** the JIRA ticket is the issue. It's also the commit's Jira ticket.
- **Only a GitHub issue:** the GitHub issue drives the work, as before.
- **Both:** the GitHub issue drives the work. Fetch the JIRA ticket too, as context (acceptance criteria,
  epic). It's the commit's Jira ticket.

## Phase 1: investigate

### 1. Fetch the issue

- The issue can be a number (`42`), `owner/repo#42` or a full URL. "Located in the backend-app repository"
  means the issue is `acme/backend-app#N`, even when the work is in the current repo
  (frontend-monorepo, vessel, marketing-sidemenu).
- Fetch the issue:
  `gh issue view <n> --repo <owner/repo> --json title,body,labels,comments,closedByPullRequestsReferences`
- If it's a sub-issue (`(n/N)` in the title, or it has a parent), also read the parent and the sibling
  sub-issues. They hold the order, what's in scope and what was cut.
- Read any PR already linked to the issue. If someone has a draft PR up, the work goes on their branch,
  so ask before starting a new one.
- Images in the body come through as links only. If the issue depends on a screenshot or an attached
  prototype (HTML or Figma), say so and ask for it instead of guessing.

**JIRA tickets** (Acme Jira through the `company-jira` MCP):
- Fetch with `jira_get_issue` (`issue_key: "PROJ-14"`). Read the summary, description, acceptance
  criteria, status and resolution, comments, issue links and the epic.
- If the JIRA tools aren't available, say the `company-jira` MCP isn't connected and ask the user to
  fix it or paste the ticket. Don't guess the contents.
- Follow the links:
  - Read the parent epic and any linked JIRA issues (duplicates, blockers, "relates to").
  - Many tickets were migrated from GitHub and point back to an issue or a PR ("ursprungligen
    backend-app#33013", a `frontend-monorepo#6386` link). Fetch those with `gh` as above, since they often
    hold the discussion and the code. A linked PR follows the draft-PR rule above.
- Attachments aren't shown inline. If the ticket depends on one, download it with
  `jira_download_attachments` or ask for it.

### 2. Check it's still open work

- `git fetch origin` and read the code on `origin/<default-branch>`, not a stale checkout.
- If the issue quotes code, a comment or an error message, grep for it. If it's gone, find the commit
  that removed it with `git log -S '<text>' --oneline origin/<default-branch>`.
- For cross-repo work, check the other side too. A UI issue may need an API that isn't merged or
  released yet. Say so, and say whether you can build against it now.

- For a JIRA ticket, check the status and resolution as well. If it's Done, Closed or Resolved, stop.
  If it's marked as a duplicate (a resolution or a comment like "duplicate of PROJ-146"), stop too.
  Report the ticket it duplicates and ask which one to work from.

If it's already done, stop and report the commit or PR.

### 3. Understand the code

- Follow the code path from start to finish: entry point → service → model/query → view.
- Find the existing pattern for this kind of change in the repo, or another domain/team that already
  solved it, and plan to follow it.
- Read the existing tests. A test that asserts the "buggy" behaviour means it may be deliberate.
  Ask about it rather than "fixing" it.
- Use Explore subagents for wide sweeps (mapping a domain, an inventory against a prototype), and
  keep the conclusions in the main thread.

### 4. Ask about the gaps, in one round

Ask everything you need in **one** AskUserQuestion round (up to 4 questions). Put the recommended
option first, marked "(Recommended)". Typical questions:

- **Jira ticket:** required in frontend-monorepo, where the commit hook rejects `NOJIRA`. Never infer
  it from history. Skip this question when the user gave a JIRA key. That key is the commit ticket.
- Product decisions the issue leaves open: who sees what, what happens with the feature flag off,
  edge cases.
- Scope calls: fix it here, or file a follow-up issue?

Don't ask about anything the issue or the code already answers. If the user said "grill me", go
deeper and keep asking until no gap is left (use the `grill-me` skill if it's available). When the
user answers "you decide" or "go with the cleanest option", take your recommended option and note it
in the plan.

## Phase 2: plan, then stop

Write the plan in chat:

- **Goal:** one sentence, and which issue or sub-issue this is (e.g. `#32499 (3/7)`).
- **Decisions:** what the user answered, plus the calls you made on their behalf.
- **Changes:** each file to create or edit, with one line on what changes in it. Follow the repo's
  existing patterns and name the one you're following.
- **Tests:** which tests to add or change, and the rule each one protects.
- **Parallel work** (when sibling issues were named):
  - A file-ownership table: which branch owns which files.
  - The few shared files this branch touches, with an additive edit at a named anchor.
  - The merge order, and what this branch must rebase onto.
  - If the user gave a plan file, follow its rules and update the file's section for this issue
    instead of inventing new rules.
- **Overlapping work:** run `scripts/overlap.sh --files <planned paths>` (a trailing `/` matches a
  directory; skip shared hot spots like `.po` files). List each open PR or other worktree that touches
  the same files. Leave the section out when nothing overlaps. It's an early warning only; the real
  check runs after implementing.
- **Out of scope / follow-ups:** what you're deliberately leaving out.
- **Verify:** the commands you'll run, and how the user can check it locally (command plus full URL).

Saving the plan:
- In frontend-monorepo, specs and plans are never committed and there's no `tasks/` dir. Save the plan
  to `~/Downloads/monorepo-port/<slug>-<issue>-plan.md` only if the user keeps plans there.
- Elsewhere, write it to `tasks/todo.md` as checkable items, per CLAUDE.md, and leave the file untracked.

**Stop here** and ask for sign-off. If the user's reply carries answers ("1. PROJ-124 2. OK. Go ahead."),
fold them into the plan and continue. If the reply changes the approach, re-plan briefly and confirm
again before editing.

## Phase 3: implement

- If a JIRA ticket is involved and it isn't In Progress yet, offer once to move it there. If the user
  says yes, call `jira_transition_issue` with the name of the start transition (e.g. "Start Progress").
  If the name doesn't match, the error lists the valid ones, so retry with the right one. Make no
  other JIRA writes: no comments, no status changes after this one.
- Branch from an up-to-date `origin/<base>` if you're not already on a fresh branch.
  - Name it in the repo's convention: backend-app `<issue>-<slug>`, monorepo `<type>/<slug>`.
  - If a sibling the plan depends on isn't merged yet, base the branch per the plan's merge order.
- Implement what the plan says. Use TDD where there's a natural test seam. If the plan turns out wrong
  mid-way (an API shape differs, a seam doesn't exist), **stop and re-plan**. Don't improvise a
  bigger change.
- Keep the repo's rules:
  - Minimal comments, only a non-obvious *why*.
  - No personal test tenant (597736/3) or real names in committed tests.
  - Domain isolation in the monorepo.
  - Utility classes over scoped styles in backend-app.
- Verify:
  - Run the tests, lint and typecheck for the touched area.
    - backend-app: `PARALLEL_WORKERS=1 bin/rails test <files>`, `bundle exec standardrb <files>`.
    - monorepo: Node 24 comes from the worktree's `.tool-versions` (no env-var prefix);
      domain vitest, typecheck, and `depcruise` at the repo root.
  - For UI changes, check them in the browser if you can. Local login:
    `/api/login/login-dev-v1/login-web-query?tenant=<id>&user=<id>`.
    A "Sidan hittades inte" page from the monorepo dev server usually means the VPN is off.

### Check for conflicting work

Before the report, run `scripts/overlap.sh` from the repo. It compares this branch's changes,
uncommitted ones included, with every open PR against the base and every other worktree of the repo
(where the other sessions work). For each overlap it test-merges both sides as if rebased onto
`origin/<base>`. It's read-only. The JSON holds:
- `conflictsWithBase`: this branch already conflicts with the base. `/draft-pr` will have to rebase.
  The other results are only name overlaps then (`mode: "names"`).
- `conflicting`: PRs and worktrees with a real conflict, and the files (`conflicts`).
- `overlapping`: they touch the same files but merge cleanly.
- `staleAgainstBase`: their branch conflicts with the base itself, so they'll rebase anyway.
- `filesTruncated`: GitHub returned only 100 of that PR's files, so the overlap may be incomplete.

Name a worktree by its session: match its branch or ticket key (`fix/paper-147` ↔ `[PROJ-147] …`)
against `ListAgents`. If no session matches, use the path.

If `conflicting` or `conflictsWithBase` is non-empty, **stop and ask** before offering `/draft-pr`.
List each hit as one line (PR or session, author, draft or ready, conflicting files). Then ask in one
AskUserQuestion with the options that fit, recommended first:
- **Draft anyway.** Whoever merges second resolves it (`/fix-conflicts`). Note the overlap in the PR.
- **Wait for theirs:** they're close to merging. `/draft-pr` after they merge, rebased onto them.
- **Stack on theirs:** branch from their branch and set the PR base to it.
- **Coordinate:** for a local session, offer to SendMessage it with the files and the plan. Never
  send without the user's yes.

Clean overlaps don't block. Mention them in one line in the report. Don't touch other worktrees or
branches whatever the answer. The check only informs the decision.

### Report

Keep it short:
- What changed, file by file, one line each.
- What you ran to verify it, with the results. Say plainly if anything failed or was skipped.
- How to test it locally: the command and the full URL.
- Any deviations from the plan, and any follow-ups.
- Conflict risk: what the check found and what the user decided, or "none".

Leave everything uncommitted unless the user said otherwise ("commit how you like, but don't push").
Offer the next step in one line: `/record-pr-demo` for UI changes, or `/draft-pr` when ready.
