#!/usr/bin/env bash
# Prints one JSON snapshot of a PR: time taken (UTC), state, draft, head, approvals (count), checks,
# Greptile, unresolved threads.
# Usage: status.sh [PR#]   (defaults to the current branch's PR)
set -euo pipefail

pr=${1:-$(gh pr view --json number -q .number)}
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
owner=${repo%/*}; name=${repo#*/}

view=$(gh pr view "$pr" --json number,url,title,state,isDraft,headRefName,baseRefName,headRefOid,reviewDecision,mergeable,reviews)
checks=$(gh pr checks "$pr" --json name,bucket,link,workflow 2>/dev/null || echo '[]')
threads=$(gh api graphql -F owner="$owner" -F repo="$name" -F pr="$pr" -f query='
query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){
  reviewThreads(first:100){nodes{id isResolved comments(first:1){nodes{author{login}}}}}}}}' \
  --jq '[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved|not) | .comments.nodes[0].author.login]')

jq -n --argjson v "$view" --argjson c "$checks" --argjson t "$threads" '{
  now: (now | floor | todate), pr: $v.number, url: $v.url, title: $v.title, state: $v.state, isDraft: $v.isDraft,
  head: $v.headRefOid, branch: $v.headRefName, base: $v.baseRefName, mergeable: $v.mergeable,
  approved: ($v.reviewDecision == "APPROVED" or any($v.reviews[]; .state == "APPROVED")),
  # Reviewers whose latest approve/request-changes/dismissed review is an approval.
  approvals: ([$v.reviews[] | select(.state | IN("APPROVED", "CHANGES_REQUESTED", "DISMISSED"))]
    | group_by(.author.login) | map(max_by(.submittedAt) | select(.state == "APPROVED")) | length),
  checks: {
    pending: [$c[] | select(.bucket == "pending") | .name],
    failed:  [$c[] | select(.bucket == "fail" or .bucket == "cancel") | {name, link}],
    passed:  ([$c[] | select(.bucket == "pass")] | length)
  },
  greptile: ([$c[] | select(.name | test("greptile"; "i")) | .bucket][0] // "absent"),
  unresolvedThreads: ($t | group_by(.) | map({(.[0]): length}) | add // {})
}'
