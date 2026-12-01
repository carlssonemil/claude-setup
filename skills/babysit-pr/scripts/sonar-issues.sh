#!/usr/bin/env bash
# Lists open SonarQube issues and failed gate conditions for a PR, one JSON object per Sonar project.
# Issues need SONAR_TOKEN (SonarQube > My Account > Security); without it only the gate summary is shown.
# Usage: sonar-issues.sh [PR#]
set -euo pipefail

pr=${1:-$(gh pr view --json number -q .number)}
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
host=https://sonarqube.example.com

# The latest sonar bot comment per project; the project key is in its dashboard link.
gh api "repos/$repo/issues/$pr/comments" --paginate \
  --jq '.[] | select(.user.login | test("sonar"; "i")) | .body' |
jq -Rs 'split("## [![Quality Gate")[1:] | map("## [![Quality Gate" + .)' |
jq -c '.[]' | while read -r body; do
  b=$(jq -r . <<<"$body")
  key=$(grep -oE 'dashboard\?id=[^&]+' <<<"$b" | head -1 | cut -d= -f2)
  gate=$(grep -qE 'Quality Gate failed' <<<"$b" && echo failed || echo passed)
  failed=$( { grep -oE '\[[^]]*\]\([^)]*\) \(required[^)]*\)' <<<"$b" || true; } | sed -E 's/\[([^]]*)\]\([^)]*\) /\1 /' | jq -Rsc 'split("\n") | map(select(. != ""))')
  if [ -n "${SONAR_TOKEN:-}" ]; then
    issues=$(curl -sf -u "$SONAR_TOKEN:" \
      "$host/api/issues/search?componentKeys=$key&pullRequest=$pr&resolved=false&ps=100" |
      jq -c '[.issues[] | {key, rule, severity, type, message, file: (.component | sub("^[^:]*:"; "")), line}]' || echo '"API error"')
  else
    issues='"NO_TOKEN: set SONAR_TOKEN to list issues"'
  fi
  jq -nc --arg key "$key" --arg gate "$gate" --argjson failed "$failed" --argjson issues "$issues" \
    '{project: $key, gate: $gate, failedConditions: $failed, issues: $issues}'
done | jq -s 'group_by(.project) | map(last)'
