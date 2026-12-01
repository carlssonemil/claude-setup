#!/usr/bin/env bash
# Fail if the repo contains anything that shouldn't be public: a value from .redactions,
# your home path, or something shaped like a secret. Also works as a git pre-commit hook.
set -uo pipefail

REPO="$(cd "$(dirname "$(realpath "$0")")/.." && pwd)" # realpath: works when run via the hook symlink
cd "$REPO"
found=0

hits() { # $1 = label, rest = grep args
  local label=$1; shift
  local out
  out=$(grep -rIn --exclude-dir=.git --exclude=.redactions --exclude=.redactions.example "$@" . 2>/dev/null)
  if [ -n "$out" ]; then echo "✗ $label"; echo "$out" | head -5 | sed 's/^/    /'; found=1; fi
}

if [ -f .redactions ]; then
  while IFS=$'\t' read -r secret _; do
    [[ -z $secret || $secret == \#* ]] && continue
    hits "contains redacted value '$secret'" -F -- "$secret"
  done < .redactions
else
  echo "note: no .redactions file, checking only home path and secret patterns"
fi

hits "contains home path $HOME" -F -- "$HOME"
hits "looks like a secret" -E -- '(ghp_|gho_|github_pat_|sk-ant-|xox[abp]-|AKIA)[A-Za-z0-9_-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY'

[ $found -eq 0 ] && echo "✓ nothing private found"
exit $found
