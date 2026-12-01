---
name: fix-conflicts
description: Brings a PR branch up to date with its base and resolves merge conflicts by understanding both sides, not by picking one. It rebases or merges depending on the PR's review state, re-runs the affected checks and pushes safely. It also handles "PR X was merged, rebase onto it" for stacked or parallel branches. Use when the user runs /fix-conflicts, or says "merge conflict in the PR, fix it", "we still have a merge conflict?", "rebase onto master", or "X has been merged, rebase this branch and check everything works".
argument-hint: "[PR# | URL] [no-push]"
---

# Fix conflicts

Invoking `/fix-conflicts` with "fix it" means: resolve the conflicts **and push**. The one
exception is `no-push`, or the user asked to look first. Every resolution decision in the report
must be visible, so the user can check it.

## 1. State of play

```bash
gh pr view <n> --json number,headRefName,baseRefName,mergeable,mergeStateStatus,reviewDecision,commits,url
git status --short            # must be clean: stop and ask if there are uncommitted changes
git fetch origin
git log --oneline origin/<base>..HEAD                       # our commits
git log --oneline HEAD..origin/<base> -- $(git diff --name-only origin/<base>...HEAD)  # what landed on our files
```

- If `mergeable` is `MERGEABLE` and the user asked about a conflict, say there's none on GitHub's side
  (it can take a minute to recompute after a push) and stop.
- Make sure you're on the PR's branch, in the right worktree. Never `cd` to the main checkout.

## 2. Rebase or merge

- **Rebase** onto `origin/<base>` (the default, and the norm in frontend-monorepo) when the branch has
  only our commits and no approvals yet.
- **Merge** `origin/<base>` into the branch instead (no history rewrite) when the PR is approved,
  someone else has commits on the branch (e.g. David's draft PR), or the user asked to merge. A force
  push on an approved PR dismisses the approvals.
- **Parent was squash-merged** ("#32498 has been merged, rebase"): our branch still contains the
  parent's original commits. Drop them with `git rebase --onto origin/<base> <last-parent-commit>`,
  so only our own commits are replayed. Check with `git log` that the result contains only our work.

## 3. Resolve each conflict

For each conflicted file:
1. Look at what the base side changed and why: `git log -p origin/<base> -- <file>`, then the PR that
   introduced it.
2. Look at what our side intended.
3. Write a result that keeps **both intents**. Typical cases are renamed symbols, moved code,
   reordered imports, and both sides adding entries to the same list.

Lockfiles and generated files: take the base version, then regenerate:
- `npm ci` / `npm install --package-lock-only` with Node 24 in the monorepo.
- `bundle install` for `Gemfile.lock`, and `yarn` for `yarn.lock` in backend-app.

Never hand-merge a lockfile.

If both sides changed the same behaviour in incompatible ways, stop and ask, with the two options laid out.

Afterwards, `grep -rn '^<<<<<<<\|^>>>>>>>' <files>` must return nothing.

## 4. Check it still works

Run at least typecheck/lint plus the tests for the touched files:
- monorepo (Node 24 comes from the worktree's `.tool-versions`, no env-var prefix): domain vitest, and
  `depcruise` at the repo root.
- backend-app: `PARALLEL_WORKERS=1 bin/rails test <files>` and `bundle exec standardrb <files>`.

When the user said "check if everything works as expected" after a parent merge, also re-check the
feature against the parent's changes: shared types, routes, API shapes.

## 5. Push and report

- After a rebase, push with `git push --force-with-lease`. After a merge, a plain `git push`. Never bare `--force`.
- Confirm with `gh pr view <n> --json mergeable,mergeStateStatus` (retry once after ~20 s if it's still `UNKNOWN`).
- Report in a few lines: rebase or merge, which files conflicted, how each was resolved (one line each),
  what you ran to verify, and the push result.
