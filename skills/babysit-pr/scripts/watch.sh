#!/usr/bin/env bash
# Polls a PR and prints ONE event line, then exits, as soon as something needs attention:
#   DONE <MERGED|CLOSED>            PR is no longer open
#   HEAD_CHANGED <sha>              someone (not this run) pushed
#   READY | DRAFT                   draft state flipped
#   CHECKS_DONE <pass|fail>         checks went from pending to finished
#   CONFLICT                        the PR became unmergeable (conflicts with base)
#   FEEDBACK <login> <kind> <url>   new review, review comment or PR comment since <since>
#   TIMEOUT <pending>               nothing happened within max-seconds; pass <pending> back as the
#                                   6th argument on the next run so a CHECKS_DONE isn't missed
#   OFF_HOURS <resume-at>           the active hours are over (wait-for/scripts/active-hours.sh)
# Ignores your own activity and bots other than Greptile.
# Usage: watch.sh <PR#> <head-sha> <since-ISO8601> [interval-seconds] [max-seconds] [pending]
# max-seconds defaults to 540, so a foreground run ends before the 10-minute tool limit.
set -uo pipefail

pr=$1; head=$2; since=$3; interval=${4:-60}; max=${5:-540}; pending_before=${6:-}
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
me=$(gh api user -q .login)
draft=$(gh pr view "$pr" --json isDraft -q .isDraft)
mergeable_before=$(gh pr view "$pr" --json mergeable -q .mergeable)

ignore='select(.user.login != $me and ((.user.type != "Bot") or (.user.login | test("greptile"; "i"))))'

# Sleeps one interval, or prints OFF_HOURS or TIMEOUT and exits.
nap() {
  read -r st arg < <("$HOME/.claude-work/skills/wait-for/scripts/active-hours.sh")
  [ "$st" = OFF_HOURS ] && { echo "OFF_HOURS $arg"; exit 0; }
  [ $((SECONDS + interval)) -ge "$max" ] && { echo "TIMEOUT ${pending_before:-}"; exit 0; }
  sleep "$interval"
}

while true; do
  v=$(gh pr view "$pr" --json state,isDraft,headRefOid,mergeable 2>/dev/null) || { nap; continue; }
  state=$(jq -r .state <<<"$v")
  [ "$state" != "OPEN" ] && { echo "DONE $state"; exit 0; }
  sha=$(jq -r .headRefOid <<<"$v")
  [ "$sha" != "$head" ] && { echo "HEAD_CHANGED $sha"; exit 0; }
  d=$(jq -r .isDraft <<<"$v")
  if [ "$d" != "$draft" ]; then [ "$d" = "true" ] && echo DRAFT || echo READY; exit 0; fi
  m=$(jq -r .mergeable <<<"$v")
  [ "$m" = "CONFLICTING" ] && [ "$mergeable_before" != "CONFLICTING" ] && { echo CONFLICT; exit 0; }
  [ "$m" != "UNKNOWN" ] && mergeable_before=$m

  c=$(gh pr checks "$pr" --json bucket 2>/dev/null || true)
  if [ -n "$c" ]; then
    pending=$(jq '[.[] | select(.bucket == "pending")] | length' <<<"$c")
    if [ "$pending_before" != "" ] && [ "$pending_before" -gt 0 ] && [ "$pending" -eq 0 ]; then
      jq -e 'any(.[]; .bucket == "fail" or .bucket == "cancel")' <<<"$c" >/dev/null \
        && echo "CHECKS_DONE fail" || echo "CHECKS_DONE pass"
      exit 0
    fi
    pending_before=$pending
  fi

  fb=$( {
    gh api "repos/$repo/pulls/$pr/reviews" --paginate 2>/dev/null \
      | jq -r --arg me "$me" --arg s "$since" ".[] | $ignore | select(.submitted_at > \$s) | \"FEEDBACK \(.user.login) review:\(.state) \(.html_url)\""
    gh api "repos/$repo/pulls/$pr/comments?since=$since" --paginate 2>/dev/null \
      | jq -r --arg me "$me" ".[] | $ignore | \"FEEDBACK \(.user.login) line-comment \(.html_url)\""
    gh api "repos/$repo/issues/$pr/comments?since=$since" --paginate 2>/dev/null \
      | jq -r --arg me "$me" ".[] | $ignore | \"FEEDBACK \(.user.login) comment \(.html_url)\""
  } | sort -u )
  [ -n "$fb" ] && { echo "$fb"; exit 0; }

  nap
done
