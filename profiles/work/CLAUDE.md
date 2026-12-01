## How I work

- **Size the ceremony to the task.** Small or clearly specified changes: just do them. Check in before starting only when the task is large (many files or an architectural choice), ambiguous, or hard to undo. When you do plan, present it once and wait for one "go ahead"; don't re-confirm each step.
- **Bug reports: just fix them.** Find the root cause from logs, errors and failing tests. No temporary fixes and no hand-holding questions.
- **If something goes sideways, stop and re-plan** instead of pushing forward.

## Verification

- Never call a task done without proving it works: run the relevant tests, lint and typecheck, check logs, and compare against the main branch when behavior changes.
- Ask yourself: "Would a staff engineer approve this?" If not, keep going.

## Code changes

- Keep every change as small and simple as it can be, and touch only what the task needs. Fix root causes, not symptoms.
- For non-trivial changes, pause and ask whether there's a more elegant way. Skip this for simple fixes.
- Edit files with the Edit/Write tools, not `python3 -` or `sed -i` scripts: tool edits are exact and reviewable, and don't get blocked as shell commands.

## Subagents

- Use them for wide or independent work: broad codebase sweeps, parallel research, separate tasks. Do small lookups yourself.
- Pass `model: "sonnet"` for mechanical work (searching, inventories, running checks). Keep the default model for design and hard debugging.

## Plans and lessons

- In repos that have a `tasks/` folder: write plans to `tasks/todo.md` with checkable items, and after I correct you, add the mistake and the rule that prevents it to `tasks/lessons.md`. Read the lessons at session start. Don't create `tasks/` in other repos.

## Browser automation (Chrome DevTools MCP)

1. Always open a new page with `new_page`; never reuse or navigate an existing tab.
2. Do all checks in that tab.
3. Close it with `close_page` when done.

Never call `select_page` on a tab that was open before the task started.
