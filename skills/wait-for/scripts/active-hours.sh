#!/usr/bin/env bash
# Says whether it's inside the active hours (local time), when checking PRs, tickets and sessions
# is worth a wake. Outside them nothing changes, so the waiting skills pause until the next start.
#   ACTIVE <seconds-left>         inside the window; <seconds-left> until it closes
#   OFF_HOURS <resume-at>         outside it; <resume-at> is the next start, ISO 8601 with offset
# ACTIVE_HOURS=<start>-<end> in whole hours, default 7-18, or "always" for no pause at all.
# ACTIVE_DAYS=<first>-<last> as ISO weekdays (1 = Monday), default 1-5.
set -uo pipefail

hours=${ACTIVE_HOURS:-7-18}
[ "$hours" = always ] && { echo "ACTIVE 86400"; exit 0; }
start=${hours%-*}; end=${hours#*-}
days=${ACTIVE_DAYS:-1-5}
first=${days%-*}; last=${days#*-}

# Epoch seconds of <hour>:00, $1 days from today. BSD date, then GNU date.
at() {
  date -v+"$1"d -v"$2"H -v0M -v0S +%s 2>/dev/null ||
    date -d "$(date -d "+$1 days" +%F) $2:00" +%s
}
iso() { date -r "$1" +%Y-%m-%dT%H:%M:%S%z 2>/dev/null || date -d "@$1" +%Y-%m-%dT%H:%M:%S%z; }
workday() { [ "$1" -ge "$first" ] && [ "$1" -le "$last" ]; }

h=$((10#$(date +%H))); dow=$(date +%u); now=$(date +%s)
if workday "$dow" && [ "$h" -ge "$start" ] && [ "$h" -lt "$end" ]; then
  if [ "$end" -ge 24 ]; then left=$(( $(at 1 0) - now )); else left=$(( $(at 0 "$end") - now )); fi
  echo "ACTIVE $left"
  exit 0
fi

# Next start: later today if today is a workday before the window, else the next workday.
n=0
if ! { workday "$dow" && [ "$h" -lt "$start" ]; }; then
  n=1
  while [ "$n" -le 7 ] && ! workday $(( (dow + n - 1) % 7 + 1 )); do n=$((n + 1)); done
fi
echo "OFF_HOURS $(iso "$(at "$n" "$start")")"
