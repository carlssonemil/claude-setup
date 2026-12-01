# My Claude Code setup

How I use [Claude Code](https://claude.com/claude-code): instructions, settings, my own skills, and every
plugin, MCP server and tool I rely on.

- **[INVENTORY.md](INVENTORY.md)**: everything I use, where it comes from and why.
- **[skills/](skills/)**: skills I wrote, mostly a PR workflow (issue → plan → PR → green CI → merged).
- **[profiles/](profiles/)**: `CLAUDE.md`, `settings.json` and status line for each profile.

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
