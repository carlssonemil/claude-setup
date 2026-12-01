---
name: pr-feedback
description: Collects unresolved review feedback on a PR (Greptile, SonarQube and human reviewers), checks each point against the code, proposes a fix or a reply per item and waits for the user's decision. It then applies the approved fixes, commits and pushes when told to, and replies to and resolves threads in the user's voice. Use when the user runs /pr-feedback, or says "we got a Greptile comment", "SonarQube left an issue", "<reviewer> left a comment, suggest a fix", or "reply and resolve the thread".
argument-hint: "[PR# | URL] [greptile | sonar | <reviewer>]"
---

# PR feedback

Two phases with a hard stop between them. **Phase 1 changes nothing.** Phase 2 does only what the
user approved, and commits or pushes only when the user's approving message says so ("fix both,
commit and push"). "Apply the fixes" on its own means edit and stop.

## Phase 1: collect, verify, propose

### Resolve the PR

The argument, the PR for the current branch (`gh pr view --json number,url,headRefName,baseRefName`),
or ask. Get `<owner>/<repo>` from `gh repo view --json nameWithOwner -q .nameWithOwner`.

### Collect

Unresolved review threads, with their ids, which you need to resolve them later:

```bash
gh api graphql -F owner=<owner> -F repo=<repo> -F pr=<n> -f query='
query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){
  reviewThreads(first:100){nodes{id isResolved isOutdated path line
    comments(first:20){nodes{databaseId author{login} body url createdAt}}}}}}}' \
  --jq '.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved|not)'
```

Also collect:
- Review bodies that carry requested changes: `gh pr view <n> --json reviews`.
- Conversation comments: `gh api repos/<owner>/<repo>/issues/<n>/comments`.
- SonarQube: the user often sends a screenshot, which is the source of truth. Otherwise read the
  `sonarqubecloud` bot comment or the failing Sonar check's details.

If the user named a source (Greptile, a reviewer's name), keep only that source. Skip threads the
user has already answered, and say which ones you skipped.

### Verify each item before agreeing with it

Bots are wrong often. Reviewers can be unclear. For every item:
1. Read the code it points at, as it is now. Outdated threads may already be fixed.
2. Decide on one verdict:
   - **Valid**: name the fix.
   - **Valid but out of scope**: a follow-up, not this PR.
   - **Not valid**: say why, citing the code.
   - **Question**: draft the answer.
3. If a reviewer's meaning is ambiguous, say so, and offer both an interpretation and a clarifying reply.

### Present, then stop

Number the items. For each one, give:
- One line on the source (`Greptile`, `SonarQube`, `@reviewer`), the file and line, and the point it makes.
- The verdict, with a one-sentence reason.
- The proposed change, as a short snippet or diff when that's clearer than prose, or the proposed reply.

End with a one-line recommendation (e.g. "Fix 1 and 3, reply to 2"). **Then wait.**

## Phase 2: do what was approved

### Apply

Make the approved fixes and nothing else. Run the relevant tests and lint for the touched files:
- backend-app: `PARALLEL_WORKERS=1 bin/rails test <files>` and `bundle exec standardrb <files>`.
- monorepo: the domain's vitest with Node 24.

Report failures rather than pushing them.

### Commit and push, only if the approval said so

Use the repo's commit convention:
- backend-app: a short message saying what changed.
- monorepo: `<type>(<JIRA>): …`, with the PR's ticket.

Add a new commit. Don't amend, so reviewers can see the delta. Use a plain `git push`. A push
re-requests review and can dismiss approvals, so never push "to tidy up" without being asked.

### Reply and resolve

Replies are in Emil's voice:
- 1–2 short sentences that sound human: plain, direct, no "Great catch!", no restating the comment,
  no bullet lists.
- Mention the commit when a fix landed (`Fixed in abc1234.`).
- When declining, give the reason in one line.
- When we followed an existing pattern, point at it ("Did it the same way invoicing does in …").

Who replies and who resolves:
- **Bots (Greptile, Sonar):** if the user approved the reply, post it and resolve the thread.
- **Humans:** show the draft reply first. Post it only when the user says so, and don't resolve a
  human's thread unless asked. Reviewers resolve their own. If the user says "give me the answer and
  I'll reply", output only the paste-ready text.

```bash
# reply in a review thread (databaseId of the thread's first comment)
gh api repos/<owner>/<repo>/pulls/<n>/comments/<comment_id>/replies -f body='<reply>'
# reply on the conversation tab
gh pr comment <n> --body '<reply>'
# resolve a thread (GraphQL thread id from Phase 1)
gh api graphql -f query='mutation{resolveReviewThread(input:{threadId:"<id>"}){thread{isResolved}}}'
```

Close with what was fixed (commit SHA), which threads were replied to or resolved, and what's left
open. If a follow-up issue was suggested, don't create it unless asked.
