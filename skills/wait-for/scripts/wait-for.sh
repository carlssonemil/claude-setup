#!/usr/bin/env bash
# Blocks, prints its result, then exits. Never links anything to a T3 thread.
#   wait-for.sh pr [--max N] [--interval N] <PR> [<PR> …]
#       PR is a URL, owner/repo#N, or a number in the current repo. Waits until ALL have merged.
#       MERGED <pr> <merge-sha>   one line per PR, once every PR has merged
#       CLOSED <pr>               a PR was closed without merging (stops at once)
#       TIMEOUT <merged>/<total>  not all merged within --max seconds; run again with the same PRs
#   wait-for.sh pause [seconds]
#       TICK                      waited the given time (for things only Claude can check, e.g. Jira)
#   Both modes print OFF_HOURS <resume-at> instead once the active hours are over (see
#   active-hours.sh, default 07-18 local time, Monday to Friday). Nothing gets checked until <resume-at>.
# Defaults suit a background run (2-hour Bash limit): --max 7000, pause 1800. Polling inside the
# script costs no tokens; each exit wakes Claude, which re-reads the whole session. So exit rarely.
# In the foreground (10-minute tool limit) pass --max 540, or pause 540 at most.
set -uo pipefail

mode=${1:?usage: wait-for.sh pr [--max N] [--interval N] <PR>… | pause [seconds]}; shift
hours_sh="$(dirname "$0")/active-hours.sh"

if [ "$mode" = pause ]; then
  read -r st arg < <("$hours_sh")
  [ "$st" = OFF_HOURS ] && { echo "OFF_HOURS $arg"; exit 0; }
  s=${1:-1800}; [ "$arg" -lt "$s" ] && s=$arg
  sleep "$s"
  read -r st arg < <("$hours_sh")
  [ "$st" = OFF_HOURS ] && echo "OFF_HOURS $arg" || echo TICK
  exit 0
fi

max=7000; interval=60
while [ $# -gt 0 ]; do
  case $1 in
    --max) max=$2; shift 2 ;;
    --interval) interval=$2; shift 2 ;;
    *) break ;;
  esac
done
[ $# -gt 0 ] || { echo "missing PR" >&2; exit 2; }

while true; do
  merged=()
  for pr in "$@"; do
    case $pr in
      */*#*) args=(-R "${pr%#*}" "${pr#*#}") ;;
      *)     args=("$pr") ;;
    esac
    v=$(gh pr view "${args[@]}" --json state,mergeCommit 2>/dev/null) || continue
    case $(jq -r .state <<<"$v") in
      MERGED) merged+=("MERGED $pr $(jq -r '.mergeCommit.oid // ""' <<<"$v")") ;;
      CLOSED) echo "CLOSED $pr"; exit 0 ;;
    esac
  done
  [ ${#merged[@]} -eq $# ] && { printf '%s\n' "${merged[@]}"; exit 0; }
  read -r st arg < <("$hours_sh")
  [ "$st" = OFF_HOURS ] && { echo "OFF_HOURS $arg"; exit 0; }
  [ $((SECONDS + interval)) -ge "$max" ] && { echo "TIMEOUT ${#merged[@]}/$#"; exit 0; }
  sleep "$interval"
done
