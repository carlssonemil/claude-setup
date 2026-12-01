---
name: fix-ci
description: Diagnoses failing CI on a PR. It reads the failed job logs, finds the root cause, tells the user whether the PR caused it or it's unrelated (flaky test, broken base branch, secrets or infra, Dependabot), and proposes a fix. It applies, pushes and watches the checks only when asked. Use when the user runs /fix-ci, or says "CI failed, why?", "CI is failing on PR N", "CI still failing", or "fix the CI".
argument-hint: "[PR# | URL] [fix | diagnose]"
---

# Fix CI

Default mode is **diagnose**: explain and propose, change nothing. Switch to **fix** mode only when
the invocation says so ("fix it", "CI failing, fix it", `fix`), and even then follow any limit the
user gave, such as "don't push until I approve".

## 1. Find what failed

```bash
gh pr view <n> --json number,headRefName,baseRefName,author,url   # no arg → current branch's PR
gh pr checks <n>                                                  # all checks with state and link
gh run view <run-id> --log-failed | tail -200                     # each failing GitHub Actions job
```

- Get run ids from `gh pr checks <n> --json name,state,link` (the link contains `/runs/<id>/`).
- If a check is external (SonarQube, Jenkins), open its details link or read the bot comment.
  Don't guess from the check name.
- If checks are still running, say so and offer to watch (step 5) instead of diagnosing half a picture.

## 2. Find the root cause and who owns it

Read the failing test or step, then the code our diff touched (`git diff origin/<base>...HEAD`).
Put the failure into one of these buckets:

| Bucket | How to tell |
|---|---|
| **Ours** | The failure is in or near files the PR changed, or reproduces locally on this branch but not on base |
| **Base is broken** | The same check fails on recent base runs: `gh run list --branch <base> --workflow "<name>" --limit 5` |
| **Flaky** | Passed on a previous attempt of the same SHA, or is a timeout or race with no relation to the diff |
| **Infra or secrets** | Auth, registry, cache or runner errors. Dependabot PRs can't read Actions secrets, so recreate them with an `@dependabot recreate` comment, or rebuild the branch |
| **PR metadata** | A check on the PR itself fails (monorepo: "Verify checklist" with unticked merge checklist boxes, "Label PR size", "Enforce domain LOC limits"). An unticked "All required testing for this PR is complete." is expected until Emil has tested: report it, never tick it |

Repo specifics:
- **frontend-monorepo:** run `depcruise` at the repo root, because the root config is stricter than the
  domain's. Snapshot failures (`vitest-browser-snapshot`) usually mean the baselines need regenerating,
  and from scratch, not patched. Node 24 comes from the worktree's `.tool-versions`, so run
  commands without an env-var prefix (if `node -v` shows below 24, run `asdf set nodejs 24.22.1` in the
  worktree; the file is git-excluded). A fresh worktree needs `npm ci`,
  the lib build and i18n codegen first.
- **backend-app:** run tests with `PARALLEL_WORKERS=1` (parallel runs fail with OOM or FK fixture
  errors) and lint with `bundle exec standardrb`.

Reproduce locally when it's cheap (a single test file, lint, typecheck). Note when a local pass
doesn't match CI.

## 3. Report, then stop (diagnose mode)

Keep it short:
- **What failed:** the check name and the one relevant error line.
- **Why:** the root cause in 1–3 sentences, with `file:line`.
- **Whose:** the bucket from step 2.
- **Fix:** what you'd change, as a snippet if it's small. If it isn't ours, say what Emil can do
  instead: rerun with `gh run rerun <id> --failed`, ping the owning team (CODEOWNERS), or wait for the
  base fix.

If Emil wants to forward it to colleagues, give the explanation as a short paste-ready paragraph.

## 4. Fix (fix mode, or after approval)

- Fix the root cause. Don't skip, disable or loosen a test to make CI green unless Emil explicitly
  chooses that.
- Run the failing check locally if you can.
- Commit in the repo's convention (see `/draft-pr`): a new commit, no amend. Push only if asked, with a
  plain `git push`.
- Rerunning a flaky job (`gh run rerun <id> --failed`) also needs a go-ahead. It's cheap, but it's visible.

## 5. Watch the result

After a push or rerun, watch in the background with the Monitor tool:

```bash
gh pr checks <n> --watch --interval 30
```

Report the final state in one line, or diagnose the new failure if one appears.
