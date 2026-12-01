#!/usr/bin/env bash
# Set up a Claude profile from this repo on a new machine.
# Usage: scripts/install.sh <profile>     e.g. work, personal
# Never overwrites an existing file; it tells you what it skipped.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE=${1:?usage: install.sh <profile>}
SRC="$REPO/profiles/$PROFILE"
[ -d "$SRC" ] || { echo "No profile '$PROFILE' in profiles/" >&2; exit 1; }

export CLAUDE_CONFIG_DIR="$HOME/.claude-$PROFILE"
mkdir -p "$CLAUDE_CONFIG_DIR/skills" "$HOME/.config/ccstatusline"

place() { # copy $1 to $2 unless $2 exists
  if [ -e "$2" ]; then echo "  skip (exists): $2"; else cp -R "$1" "$2"; echo "  added: $2"; fi
}

echo "Profile files → $CLAUDE_CONFIG_DIR"
place "$SRC/CLAUDE.md" "$CLAUDE_CONFIG_DIR/CLAUDE.md"
place "$SRC/settings.json" "$CLAUDE_CONFIG_DIR/settings.json"
[ -f "$SRC/ccstatusline.json" ] && place "$SRC/ccstatusline.json" "$HOME/.config/ccstatusline/settings.$PROFILE.json"

echo "Own skills"
for d in "$REPO"/skills/*/; do place "${d%/}" "$CLAUDE_CONFIG_DIR/skills/$(basename "$d")"; done

echo "Plugins (enabled ones from settings.json)"
jq -r '.extraKnownMarketplaces // {} | to_entries[] | select(.value.source.source == "github") | .value.source.repo' "$SRC/settings.json" |
  while read -r repo; do claude plugin marketplace add "$repo" || true; done
jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$SRC/settings.json" |
  while read -r plugin; do claude plugin install "$plugin" || true; done

echo "Third-party skills (from third-party/skills-lock.json)"
jq -r '.skills | to_entries[] | "\(.value.source) \(.key)"' "$REPO/third-party/skills-lock.json" |
  while read -r source skill; do npx -y skills add "$source" --skill "$skill" --global --agent claude-code --yes || true; done

cat <<EOF

Done. Still manual:
  - alias claude-$PROFILE='CLAUDE_CONFIG_DIR=~/.claude-$PROFILE claude'   (add to ~/.zshrc)
  - fill in autoMode.environment in $CLAUDE_CONFIG_DIR/settings.json, or delete the block
  - log in to claude.ai connectors and org plugins (see INVENTORY.md)
EOF
