# Inventory

Everything in my Claude Code setup. W = work profile, P = personal profile.
Last reviewed: 2026-12-01.

## Apps and CLIs

| Tool | What it does for me | Profile |
|---|---|---|
| [Claude Code](https://claude.com/claude-code) (native install) | The agent. Run through the `claude-work` / `claude-personal` aliases. | W P |
| [T3 Code](https://t3.codes/) | My main app. GUI where I run Claude Code sessions as threads, side by side. `wait-for` waits on other T3 sessions. | W P |
| [ccstatusline](https://github.com/sirmalloc/ccstatusline) | Status line: repo, branch, model, context %, session clock, cost (W) or usage (P). | W P |
| [skills CLI](https://github.com/vercel-labs/skills) (`npx skills`) | Installs third-party skills into `~/.agents/skills` and symlinks them into each profile. | W P |
| [gh](https://cli.github.com) | GitHub access for almost every skill in `skills/`. | W |
| `jq` | JSON processing in skill scripts and in this repo's scripts. | W P |
| Greptile, SonarQube | Code review bots on our PRs. `babysit-pr` and `pr-feedback` act on their findings. | W |
| Playwright | Records PR demo videos (`record-pr-demo`). | W |

## Settings highlights

Full files: [profiles/work/settings.json](profiles/work/settings.json), [profiles/personal/settings.json](profiles/personal/settings.json).

- **Auto mode** (`permissions.defaultMode: auto`) in both profiles. Work adds `autoMode.soft_deny` rules
  (never publish a release, because that deploys to production) and an `autoMode.environment`
  description of the org. That description is a template here, since the real one describes internal infrastructure.
- **Model**: work `opus[1m]` with per-model effort (`modelSettings`), personal `sonnet`.
- **`tui: fullscreen`** in both.
- **`skillOverrides`** in work turns off the design skills, so they don't
  crowd out the work skills.

## Plugins

| Plugin | Marketplace | W | P | Why |
|---|---|---|---|---|
| [superpowers](https://github.com/obra/superpowers) | claude-plugins-official | on | on | Process skills: brainstorming, plans, TDD, systematic debugging, verification before done. |
| chrome-devtools-mcp | claude-plugins-official | on | on | Drives Chrome through DevTools (MCP server plus debugging skills). |
| frontend-design | claude-plugins-official | off | on | Frontend design guidance. |
| context7 | claude-plugins-official, upstash/context7 | off | on | Current library docs. Work gets it as a claude.ai connector instead. |
| [claude-mem](https://github.com/thedotmack/claude-mem) | thedotmack | off | on | Memory across sessions. |
| claude-code-setup | claude-plugins-official | off | on | Setup helpers. |
| typescript-lsp | claude-plugins-official | project | | TypeScript language server, enabled only in the frontend monorepo. |
| Company Jira plugin | org-managed (claude.ai) | on | | Jira MCP server plus `jira-ticket-ops` and `jira-create-ticket` skills. Internal. |
| claude-data | org-managed (claude.ai) | on | | Certified data queries for the org. |

## MCP servers

| Server | How it's connected | Profile |
|---|---|---|
| GitHub | HTTP, user scope (auth still comes from Paradev, see [Previously used](#previously-used)) | W |
| Neon | HTTP, user scope, Neon's hosted server (`https://mcp.neon.tech/mcp`) with OAuth | P |
| Chrome DevTools | From the chrome-devtools-mcp plugin | W P |
| Context7 | Plugin (P), claude.ai connector (W) | W P |
| Company Jira | From the org Jira plugin, OAuth with company SSO | W |
| claude.ai connectors | Slack, Figma, Google Drive, Claude Docs, Claude Data. Also available: Airtable, BigQuery, Google Docs/Sheets/Slides, Storyblok, zeroheight, and some internal ones | W |

## Skills

### Mine ([skills/](skills/))

They chain into one PR workflow: `fix-issue` → `draft-pr` → `babysit-pr`, which calls `fix-ci`,
`fix-conflicts` and `pr-feedback` as needed.

| Skill | What it does |
|---|---|
| [fix-issue](skills/fix-issue/SKILL.md) | GitHub issue or Jira ticket → investigation → plan → sign-off → implementation. Checks for conflicts with parallel work. Never commits. |
| [draft-pr](skills/draft-pr/SKILL.md) | Renames the branch to convention, cleans the diff, commits, pushes, opens a draft PR with a short description from the template. |
| [babysit-pr](skills/babysit-pr/SKILL.md) | Keeps a PR moving until merged: conflicts, CI, Greptile/Sonar findings, reviewer feedback, push notifications. |
| [fix-ci](skills/fix-ci/SKILL.md) | Finds the root cause of a failed check and says whether the PR caused it. |
| [fix-conflicts](skills/fix-conflicts/SKILL.md) | Rebases or merges onto the base, resolving conflicts by understanding both sides. |
| [pr-feedback](skills/pr-feedback/SKILL.md) | Collects unresolved review comments, proposes a fix or reply per item, then applies, replies and resolves. |
| [wait-for](skills/wait-for/SKILL.md) | Waits for another session, a Jira status or a PR merge, then continues. |
| record-pr-demo | Records a reviewer-paced Playwright demo video of a PR. **Not published**: too tied to internal apps. |

### Third-party, installed with `npx skills` ([lock file](third-party/skills-lock.json))

On in personal, switched off in work.

| Source | Skills |
|---|---|
| [emilkowalski/skill](https://github.com/emilkowalski/skill) | animation-vocabulary, apple-design, emil-design-eng, find-animation-opportunities, improve-animations, pick-ui-library, prototype, review-animations |
| [Leonxlnx/taste-skill](https://github.com/Leonxlnx/taste-skill) | brandkit, design-taste-frontend, full-output-enforcement, gpt-taste, high-end-visual-design, imagegen-frontend-mobile, imagegen-frontend-web, minimalist-ui, redesign-existing-projects |
| [anthropics/skills](https://github.com/anthropics/skills) | frontend-design |
| [coreyhaines31/marketingskills](https://github.com/coreyhaines31/marketingskills) | copywriting |
| [vercel-labs/skills](https://github.com/vercel-labs/skills) | find-skills |
| [vercel-labs/next-skills](https://github.com/vercel-labs/next-skills) | next-best-practices |
| [shadcn/ui](https://github.com/shadcn/ui) | shadcn |
| impeccable | impeccable (installed without the lock file; source TODO) |

### From plugins and apps

| Source | Skills |
|---|---|
| superpowers plugin | brainstorming, writing-plans, executing-plans, subagent-driven-development, test-driven-development, systematic-debugging, verification-before-completion, requesting/receiving-code-review, using-git-worktrees, finishing-a-development-branch, dispatching-parallel-agents, writing-skills |
| chrome-devtools-mcp plugin | chrome-devtools, a11y-debugging, cookie-debugging, debug-optimize-lcp, memory-leak-debugging, troubleshooting |
| claude.ai (synced to the account) | Anthropic: pdf, docx, pptx, xlsx. Anthropic examples: skill-creator, deep-research, docs, google-workspace, chrome-browser, built-in-browser, computer-use, import-memory, morning. Org: grill-me, an internal UI component library skill. |

## Previously used

| Tool | What it did | Still left in my config |
|---|---|---|
| Paradev (formerly Superset) | Workspace app for running agents side by side. Replaced by T3 Code. | Notification hooks (`notify.sh` on session events, `artifact-guard.sh` before `Artifact`) in both profiles' `settings.json`, which do nothing outside Paradev. Its `superset:*` skills. The auth helper for the GitHub MCP server. |

The Paradev leftovers are kept on purpose, so switching back to Paradev needs no setup. To drop Paradev
for good: delete the `hooks` block from both `settings.json` files, remove the `superset` skills folder, and
reconnect the GitHub MCP server with its own auth (for example GitHub's hosted MCP server).
