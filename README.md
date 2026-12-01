# My Claude Code setup

How I use [Claude Code](https://claude.com/claude-code): instructions, settings, my own skills, and every
plugin, MCP server and tool I rely on.

- **[INVENTORY.md](INVENTORY.md)**: everything I use, where it comes from and why.
- **[skills/](skills/)**: skills I wrote, mostly a PR workflow (issue → plan → PR → green CI → merged).
- **[profiles/](profiles/)**: `CLAUDE.md`, `settings.json` and status line for each profile.

## My workflow at work

I work in [T3 Code](https://github.com/pingdotgg/t3code), one thread per issue, and usually have
3–5 threads going at once. Each thread has its own git worktree, so the threads never share a checkout.
The skills in [`skills/`](skills/) carry an issue from ticket to merged PR, and my job is mostly to make
the decisions: answer questions, sign off plans, review diffs and approve pushes.

```mermaid
flowchart LR
    A["New thread<br/>/fix-issue 123"] --> B["Investigate +<br/>one round of questions"]
    B --> C{"Plan<br/>sign-off"}
    C -->|go ahead| D["Implement +<br/>verify"]
    D --> E["I review the diff"]
    E --> F["/draft-pr"]
    F --> G["/babysit-pr"]
    G -->|conflicts| H["fix-conflicts"]
    G -->|red CI| I["fix-ci"]
    G -->|review comments| J["pr-feedback"]
    H & I & J --> G
    G --> K(["Merged"])
```

1. **Start a thread per issue.** I open a new T3 thread and run `/fix-issue <issue>`. It takes a GitHub
   issue, a Jira key or both. It reads the ticket, its parent and siblings, and the code on the latest
   base, and stops early if the work is already done.
2. **Answer once, sign off once.** It asks everything it needs in a single round of questions, then
   writes a plan: the files it will change, the tests, and what's out of scope. Nothing is edited until
   I say go.
3. **Implement and verify.** It implements and runs the tests, lint and type checks, but never commits.
   Before handing over, it checks the open PRs and **the other threads' worktrees** for files that
   overlap, and test-merges them to catch conflicts between my own parallel threads early.
4. **Open the PR.** After I've read the diff, `/draft-pr` names the branch to convention, commits,
   pushes and opens a draft PR with a short description from the repo's template.
5. **Babysit until merged.** `/babysit-pr` loops until the PR is merged: it fixes conflicts
   (`fix-conflicts`) and failing CI (`fix-ci`), handles Greptile and SonarQube findings, and drafts
   answers to reviewers (`pr-feedback`). It sends me a push notification when it needs me, and once the
   PR is approved it won't push without my go, because a push would dismiss the approvals.

**Running 3–5 threads at once.** Most of a thread's time goes to waiting: on me at the plan sign-off,
on CI, on reviewers. So while one thread waits I'm answering another. Two things keep parallel threads
from stepping on each other:

- **Planning siblings together.** `/fix-issue 124 parallel: #125 #126` plans which branch owns which
  files, and the merge order, so sub-issues of the same epic can be built side by side.
- **Waiting on another thread.** When one branch has to build on another, `/wait-for #456 then rebase
  onto it` holds the thread until that PR merges, then continues. It can also wait for another
  thread to finish or for a Jira ticket to reach a status.

## Two profiles

I keep work and personal use apart with two config directories and two shell aliases:

```sh
alias claude-work='CLAUDE_CONFIG_DIR=~/.claude-work claude'
alias claude-personal='CLAUDE_CONFIG_DIR=~/.claude-personal claude'
```

Each profile has its own login, settings, plugins and memory. Both symlink `projects/` and history to
`~/.claude` so they share session history.

| | Work | Personal |
|---|---|---|
| Model | Opus, 1M context, effort medium | Sonnet |
| Permissions | Auto mode with an org description and soft-deny rules | Auto mode |
| My skills | All of `skills/` | None |
| Third-party design skills | Installed but switched off (`skillOverrides`) | On |
| Plugins | superpowers, chrome-devtools-mcp | Those plus context7, frontend-design, claude-mem, claude-code-setup |

## Repo layout

```
profiles/<name>/CLAUDE.md          global instructions for that profile
profiles/<name>/settings.json      settings, autoMode.environment turned into a template
profiles/<name>/ccstatusline.json  status line config (ccstatusline)
skills/                            my own skills
third-party/skills-lock.json       lock file for skills installed with `npx skills`
scripts/export.sh                  live config → this repo (redacted)
scripts/check-public.sh            fails if anything private is in the repo
scripts/install.sh                 this repo → a new machine
```

## Keeping it up to date

The live config in `~/.claude-work` and `~/.claude-personal` is the source of truth. This repo is a
redacted copy of it, so don't symlink the repo back into the config dirs.

```sh
scripts/export.sh        # copies, redacts, then runs check-public.sh
git diff                 # review
git commit -am "Update setup"
```

Redaction replaces company names, internal hosts and repos with placeholders such as `acme/backend-app`
and `jira.example.com`. The real pairs live in `.redactions`, which is gitignored (format in
`.redactions.example`). Skills too tied to internal systems to publish at all are listed in
`PRIVATE_SKILLS` in `export.sh` and in the inventory.

Run the check before every commit as a pre-commit hook:

```sh
ln -s ../../scripts/check-public.sh .git/hooks/pre-commit
```

## Using it on a new machine

```sh
git clone <this repo> && cd <repo>
scripts/install.sh personal     # or: work
```

It never overwrites existing files. It copies the profile's `CLAUDE.md`, settings, status line and my
skills, adds the plugin marketplaces, installs the enabled plugins, and reinstalls the
third-party skills from the lock file. Needs `claude`, `jq` and `npx`.

The script doesn't install the desktop apps, claude.ai connectors or org-managed plugins.
[INVENTORY.md](INVENTORY.md) lists them.

**Borrowing a single piece?** Copy a folder from `skills/` into `~/.claude/skills/`, or merge parts of
`settings.json` into your own. My skills assume `gh`, and some assume Greptile and SonarQube on the repo.
