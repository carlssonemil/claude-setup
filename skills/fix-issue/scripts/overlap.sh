#!/usr/bin/env bash
# Finds other work that touches the same files as this branch: open PRs against the base, and other
# worktrees of this repo (other sessions), uncommitted changes included. For each overlap it test-merges
# both sides with `git merge-tree` and reports whether they conflict. Writes nothing to the repo.
# Usage: overlap.sh [--base <branch>] [--files <path|dir/>...]
#   --files  check planned paths (a trailing / matches a whole directory) instead of the current diff;
#            name overlap only, no test merge.
set -euo pipefail

base=""; planned=()
while (($#)); do
  case $1 in
    --base) base=$2; shift 2 ;;
    --files) shift; while (($#)) && [[ $1 != --* ]]; do planned+=("$1"); shift; done ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
base=${base:-$(gh repo view --json defaultBranchRef -q .defaultBranchRef.name)}
git fetch -q origin "$base"
top=$(git rev-parse --show-toplevel)
branch=$(git branch --show-current)

# Changed paths of a checkout relative to origin/$base, uncommitted and untracked included.
changed() {
  local dir=$1 mb
  mb=$(git -C "$dir" merge-base "origin/$base" HEAD 2>/dev/null) || return 0
  { git -C "$dir" diff --name-only "$mb"; git -C "$dir" ls-files --others --exclude-standard; } | sort -u
}
# A commit holding a checkout's tracked state, uncommitted edits included (no side effects).
snapshot() { local s; s=$(git -C "$1" stash create 2>/dev/null); echo "${s:-$(git -C "$1" rev-parse HEAD)}"; }

if ((${#planned[@]})); then mode=planned; ours=$(printf '%s\n' "${planned[@]}")
else mode=diff; ours=$(changed "$top"); fi
[[ -z $ours ]] && { jq -n --arg m "$mode" '{mode:$m, files:0, note:"no changes to compare"}'; exit 0; }

# Paths in $2 that overlap $1 (exact match, or under a planned directory).
overlap() {
  jq -rn --arg a "$1" --arg b "$2" '
    ($a|split("\n")|map(select(.!=""))) as $o | ($b|split("\n")|map(select(.!=""))) as $t
    | $t[] | select(. as $f | any($o[]; . as $p | $p == $f or (($p|endswith("/")) and ($f|startswith($p))))) '
}
# Replays a commit onto origin/$base in memory (a dangling commit, no refs). Fails when that conflicts.
rebased() {
  local out
  out=$(git merge-tree --write-tree --no-messages "origin/$base" "$1" 2>/dev/null) || return 1
  git commit-tree "$(head -1 <<<"$out")" -p "origin/$base" -m overlap
}
# Prints the shared paths ($2) that conflict when both sides land on origin/$base; empty when clean.
# If their branch can't be replayed onto base (it's stale), merge it as is.
conflicts() {
  [[ $mode == diff ]] || return 0
  local theirs out
  if theirs=$(rebased "$1"); then
    out=$(git merge-tree --write-tree --name-only --no-messages --merge-base="origin/$base" \
      "$ours_commit" "$theirs" 2>/dev/null) && return 0
  else
    out=$(git merge-tree --write-tree --name-only --no-messages "$ours_commit" "$1" 2>/dev/null) && return 0
  fi
  comm -12 <(tail -n +2 <<<"$out" | sed '/^$/d' | sort -u) <(sort -u <<<"$2")
}
stale() { rebased "$1" >/dev/null && echo false || echo true; }

base_conflicts=""
if [[ $mode == diff ]] && ! ours_commit=$(rebased "$(snapshot "$top")"); then
  base_conflicts=$(git merge-tree --write-tree --name-only --no-messages "origin/$base" "$(snapshot "$top")" \
    | tail -n +2 | sed '/^$/d' | sort -u || true)
  mode=names   # can't test-merge until this branch is rebased; fall back to name overlap
fi

prs=$(gh pr list --state open --base "$base" --limit 300 \
  --json number,title,url,isDraft,author,headRefName,files)
mine=$(gh pr list --state all --author "@me" --limit 300 --json headRefName,state,number)
results='[]'

# Other worktrees first: their state is newer than any pushed PR head.
seen_branches=("$branch")
while IFS=$'\t' read -r wt wt_branch; do
  [[ $wt == "$top" || ! -d $wt ]] && continue
  state=$(jq -r --arg b "$wt_branch" '[.[]|select(.headRefName==$b)][0].state // ""' <<<"$mine")
  [[ $state == MERGED || $state == CLOSED ]] && continue
  hit=$(overlap "$ours" "$(changed "$wt")")
  [[ -z $hit ]] && continue
  seen_branches+=("$wt_branch")
  pr=$(jq -r --arg b "$wt_branch" '[.[]|select(.headRefName==$b)][0].number // ""' <<<"$prs")
  c=""; st=null
  if [[ $mode == diff ]]; then head=$(snapshot "$wt"); c=$(conflicts "$head" "$hit"); st=$(stale "$head"); fi
  results=$(jq --arg wt "$wt" --arg b "$wt_branch" --arg pr "$pr" --arg h "$hit" --arg c "$c" --argjson st "$st" \
    '. + [{kind:"worktree", path:$wt, branch:$b, pr:($pr|if .=="" then null else tonumber end), staleAgainstBase:$st,
           files:($h|split("\n")), conflicts:($c|split("\n")|map(select(.!="")))}]' <<<"$results")
done < <(git worktree list --porcelain | awk '/^worktree /{p=substr($0,10)} /^branch /{sub("refs/heads/","",$2); print p"\t"$2}')

seen=$(printf '%s\n' "${seen_branches[@]}" | jq -R . | jq -s .)
while IFS= read -r row; do
  n=$(jq -r .number <<<"$row")
  hit=$(overlap "$ours" "$(jq -r '.files[].path' <<<"$row")")
  [[ -z $hit ]] && continue
  c=""; st=null
  if [[ $mode == diff ]] && git fetch -q origin "pull/$n/head" 2>/dev/null; then
    head=$(git rev-parse FETCH_HEAD); c=$(conflicts "$head" "$hit"); st=$(stale "$head")
  fi
  results=$(jq --argjson r "$row" --arg h "$hit" --arg c "$c" --argjson st "$st" \
    '. + [{kind:"pr", pr:$r.number, title:$r.title, url:$r.url, author:$r.author.login, draft:$r.isDraft,
           staleAgainstBase:$st,
           branch:$r.headRefName, filesTruncated:(($r.files|length)>=100),
           files:($h|split("\n")), conflicts:($c|split("\n")|map(select(.!="")))}]' <<<"$results")
done < <(jq -c --argjson seen "$seen" '.[] | select(.headRefName as $b | $seen | index($b) | not)' <<<"$prs")

jq --arg m "$mode" --arg base "$base" --argjson n "$(wc -l <<<"$ours")" --arg bc "$base_conflicts" \
  '{mode:$m, base:$base, files:$n, conflictsWithBase:($bc|split("\n")|map(select(.!=""))),
    conflicting:map(select(.conflicts|length>0)),
    overlapping:map(select(.conflicts|length==0))}' <<<"$results"
