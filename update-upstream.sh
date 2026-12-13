#!/usr/bin/env bash
# Bring in Omarchy's latest dock: copy the packaged omarchy.dock onto the
# `upstream` branch, then merge it into `main`, keeping our changes.
# Run from this directory after an Omarchy update. Stops on a merge conflict.
set -euo pipefail
cd "$(dirname "$0")"

src="${OMARCHY_PATH:-/usr/share/omarchy}/shell/plugins/dock"
version=$(pacman -Q omarchy 2>/dev/null | awk '{print $2}' || echo unknown)

[[ -z $(git status --porcelain) ]] || { echo "Commit or stash your changes first."; exit 1; }
[[ $(git branch --show-current) == main ]] || { echo "Run this on main."; exit 1; }

# Update the upstream branch in a temporary worktree, so the live plugin files
# (which the shell reloads on every change) are only touched by the merge.
tmp=$(mktemp -d)
trap 'git worktree remove --force "$tmp" >/dev/null 2>&1 || true' EXIT
git worktree add -q "$tmp" upstream
find "$tmp" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -r "$src"/. "$tmp"/
git -C "$tmp" add -A
if git -C "$tmp" diff --cached --quiet; then
  echo "Upstream dock unchanged (omarchy $version)."
  exit 0
fi
git -C "$tmp" commit -q -m "Upstream omarchy.dock from Omarchy $version"
echo "Upstream updated to omarchy $version; merging into main..."
git merge --no-edit upstream
echo "Merged. Restart the shell to load it: omarchy restart shell"
