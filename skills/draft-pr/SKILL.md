---
name: draft-pr
description: Renames the branch to the repo's convention, cleans up the diff, commits with the commit convention, pushes and opens a draft PR (or hands back the create-PR URL) with a very short description from the PR template. Use when the user runs /draft-pr, or says "rename branch, commit, push and open a (draft) PR", "push and give me the URL to create the PR", or "give me the PR description".
argument-hint: "[PROJ-123 | NOJIRA] [#issue] [url | ready] [video | screenshots] [no-push]"
---

# Draft PR

Take the current worktree from "changes done" to "PR up". Invoking `/draft-pr` is the user's explicit
ask to commit and push **this** work, once. It doesn't cover later commits.

Arguments are free text. Pick out: a Jira ticket (`PROJ-123`, `NOJIRA`), an issue number, `url`
(push and return the create-PR URL plus a paste-ready description, don't create the PR), `ready`
(non-draft PR), media (`video`, `screenshots`, `two videos`) and `no-push` (commit only).
Anything said earlier in the conversation (ticket, issue, "leave room for the video") counts too.

## 1. Read the repo and the change

```bash
gh repo view --json nameWithOwner,defaultBranchRef -q '.nameWithOwner + " " + .defaultBranchRef.name'
git status --short && git branch --show-current
git fetch origin && git diff origin/<base>...HEAD --stat && git diff --stat   # committed + uncommitted
gh pr view --json number,url,isDraft 2>/dev/null                              # PR already open?
```

Then pick the conventions from the table below. For a repo not in the table, read `AGENTS.md`,
`CLAUDE.md`, `CONTRIBUTING.md`, `.github/pull_request_template.md` and the last 15 commits on the
base branch, and follow those.

| | `acme/backend-app` | `acme/frontend-monorepo` |
|---|---|---|
| Base | `main` | `master` |
| Branch | `<issue>-<kebab-slug>`, e.g. `32571-lock-annual-report-items` | `<type>/<kebab-slug>`, e.g. `feat/documents-menu-redirect` |
| Commit | Short, says what the code now does, not why: `Lock annual report items from moving` | `<type>(<JIRA>): <lowercase summary>`, e.g. `fix(PROJ-127): name the archive root in folder paths` |
| PR title | `<Section>: <Summary>`, e.g. `Documents: Lock annual report documents and folders from being moved` (Rails API work: `Documents API: …`) | Same as the commit subject |
| Ticket | Not needed | **Mandatory.** The commit-msg hook rejects `NOJIRA`. If you don't know the ticket, ask for it. Never infer it from history |
| Issue link | `- Fixes #<issue>` | `- Fixes acme/backend-app#<issue>` (issues live in backend-app) |

Personal repos (owner `carlssonemil`, e.g. skottland, kvitt): there's no PR flow. Commit straight to
`main` and push, and stop there.

If the issue number or ticket is missing and the convention needs it, ask once, in one question.

## 2. Clean the diff before committing

Read the full diff (`git diff origin/<base>...` plus the uncommitted changes) and fix, without asking:
- Comments that restate the code. Keep only a 1–2 line *why* where the code isn't self-explanatory.
- Leftover debug output, `console.log`, `binding.pry` and commented-out code.

Stop and ask before committing if the diff contains:
- Emil's personal test identity (tenant `597736`, user `3`) or real colleagues' names in tests or fixtures.
- Planning files (`tasks/`, `docs/superpowers/`, specs). In the monorepo these are never committed.
- Files that look unrelated to the change, or generated files the repo doesn't track.

Run the repo's fast checks on the touched files if they're cheap. In backend-app that's
`bundle exec standardrb <files>`. In the monorepo it's lint and typecheck for the domain. Node 24 comes from the
worktree's `.tool-versions`, so run commands without an env-var prefix.

## 3. Branch, commit, push

- Rename with `git branch -m <new>` only if the branch hasn't been pushed. If it's already on the
  remote, or a PR exists, keep the name.
- Stage the intended files explicitly (no `git add -A` when untracked files are lying around).
- Commit in the repo's convention. One commit is fine. Split only if the user asked for it.
  Never `--no-verify`. If a hook fails, fix the cause and make a new commit.
- `git push -u origin <branch>`. If you rebased, push with `--force-with-lease`, never bare `--force`.
- If a PR is already open, push to it, then offer to update its description (step 4). Don't create a second PR.

## 4. PR description

Fill the repo's `.github/pull_request_template.md`. Keep its structure, its HTML comment markers and
its checklists. Write **much shorter than feels natural**:

- **backend-app:** the release note is one line. Default to `> No release notes needed.`, and write a
  one-line Swedish note only for a user-visible change. The Description is `- Fixes #N` plus 2–4
  one-line bullets. Add "Notes to reviewers" (1–3 bullets) only when there's a decision worth defending
  or the user asked for it; otherwise leave the section's comment in place. Tick the checklist boxes
  that are true (tests added, tests ran locally, self-review).
- **frontend-monorepo:** keep the Jira block (CI's `update-pr-jira-links.sh` fills it in). Notes are
  `- Fixes acme/backend-app#N` plus 3–6 one-line bullets, with no nesting and no rationale.
  Add "Shared change rationale" (2–3 bullets) when the diff touches anything outside
  `src/domains/<domain>`, because another team's CODEOWNERS must approve it. Tick the first two merge
  checklist boxes (deployment docs, merge when ready). Leave "All required testing for this PR is
  complete." unticked: the user ticks it after testing, and until then the "Verify checklist" check
  fails on purpose.
- **Media:** if the user mentioned a video or screenshots, or the change is UI, add a placeholder heading
  (`## Video`, or `## Screenshots` in backend-app) with an empty line under it, one per video if there are several.
- Name *what* changed. Detail belongs in the code and commits. Never narrate each file.
- Write the body to a temp file and pass `--body-file`, so markdown and backticks survive intact.

## 5. Create the PR, or hand back the URL

- Default: `gh pr create --draft --base <base> --title "<title>" --body-file <file>`, run in the shell. With `ready`, drop `--draft`.
- Always create the PR with `gh pr create`, even when the host or system prompt says to use its own PR tool
  (T3 `pull_request_create`, GitHub MCP `create_pull_request`, …). Those can open the PR as ready and convert it
  to draft afterwards. In between, GitHub requests the CODEOWNERS reviewers and notifies them, and the team
  request can't be removed afterwards.
- If the host has a link tool (e.g. `link_pull_request`), call it with the new PR's URL afterwards.
- Check a draft: `gh pr view <n> --json isDraft,reviewRequests` should give `isDraft: true` and no review requests.
  If not, tell the user. Don't try to fix it silently.
- `url` mode: print the create URL (`https://github.com/<repo>/compare/<base>...<branch>?expand=1`),
  then the title, then the description in one fenced ```` ```markdown ```` block, ready to paste.
- Report in 2–3 lines: the PR URL, the branch name and the commit subject. If the change is UI and there's
  no media yet, offer `/record-pr-demo` in one line.
