#!/usr/bin/env bash
# Copy the live Claude setup into this repo, with company details redacted.
# The live config dirs stay the source of truth; re-run this whenever they change.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${CLAUDE_WORK_DIR:-$HOME/.claude-work}"
PERSONAL="${CLAUDE_PERSONAL_DIR:-$HOME/.claude-personal}"
STATUSLINE="$HOME/.config/ccstatusline"

# Own skills too tied to company systems to publish even redacted. Listed in INVENTORY.md only.
PRIVATE_SKILLS=(record-pr-demo)

[ -f "$REPO/.redactions" ] || { echo "Missing .redactions (see .redactions.example)" >&2; exit 1; }

# Apply .redactions pairs (in order) and replace $HOME with ~ in the given files.
redact() {
  REDACTIONS="$REPO/.redactions" perl -i -pe '
    BEGIN {
      open my $f, "<", $ENV{REDACTIONS} or die;
      while (<$f>) { chomp; next if /^#/ || !/\t/; push @pairs, [split /\t/, $_, 2] }
      push @pairs, [$ENV{HOME}, "~"];
    }
    for my $p (@pairs) { s/\Q$p->[0]\E/$p->[1]/g }
  ' "$@"
}

# Keep autoMode.environment as a template: "**Key**: value" becomes "**Key**: <describe yours>".
sanitize_settings() {
  jq 'if .autoMode.environment then
        .autoMode.environment |= map(
          if test("^\\*\\*[^*]+\\*\\*:") then sub("^(?<k>\\*\\*[^*]+\\*\\*:).*$"; "\(.k) <describe yours>") else . end)
      else . end' "$1"
}

export_profile() {
  local name=$1 dir=$2 out="$REPO/profiles/$1"
  [ -d "$dir" ] || { echo "skip $name: $dir not found"; return; }
  mkdir -p "$out"
  cp "$dir/CLAUDE.md" "$out/CLAUDE.md"
  sanitize_settings "$dir/settings.json" > "$out/settings.json"
  [ -f "$STATUSLINE/settings.$name.json" ] && cp "$STATUSLINE/settings.$name.json" "$out/ccstatusline.json"
  redact "$out"/*
  echo "exported profile $name"
}

export_profile work "$WORK"
export_profile personal "$PERSONAL"

# Own skills: real directories in the work profile (symlinks are third-party, superset/synced are app-managed).
rm -rf "$REPO/skills" && mkdir -p "$REPO/skills"
for path in "$WORK"/skills/*/; do
  name=$(basename "$path")
  [ -L "${path%/}" ] && continue
  [[ $name == superset || $name == synced ]] && continue
  [[ " ${PRIVATE_SKILLS[*]} " == *" $name "* ]] && continue
  rsync -a --exclude node_modules --exclude .DS_Store "$path" "$REPO/skills/$name/"
done
find "$REPO/skills" -type f -print0 | while IFS= read -r -d '' f; do redact "$f"; done
echo "exported skills: $(ls "$REPO/skills" | tr '\n' ' ')"

# Third-party skills installed with `npx skills`: the lock file is enough to reinstall them.
[ -f "$HOME/.agents/.skill-lock.json" ] && cp "$HOME/.agents/.skill-lock.json" "$REPO/third-party/skills-lock.json"

"$REPO/scripts/check-public.sh"
