#!/usr/bin/env bash
# Checks that each plugin's documents are in step with the plugin. Changes nothing.
# Run from anywhere: bash .github/scripts/docs-check.sh [base]
#   base: a commit or branch to compare with (on a pull request, the branch it goes into). With it, a change to what
#         a plugin ships (skills, commands, hooks, plugin.json) must come with a change to that plugin's CHANGELOG.md.
# DOCS_CHECK_ROOT: the repository to check, this one if not set (the check's own test uses it).
set -u
root=${DOCS_CHECK_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}; base=${1:-}; fail=0
cd "$root" || exit 2
bad() { echo "docs-check: $1"; fail=1; }
words="zero one two three four five six seven eight nine ten eleven twelve"
changed=
if [ -n "$base" ]; then changed=$(git diff --name-only "$base...HEAD") || { echo "docs-check: cannot compare with $base"; exit 2; }; fi
found=0
for manifest in plugins/*/.claude-plugin/plugin.json; do
  [ -f "$manifest" ] || continue; found=1
  p=${manifest%/.claude-plugin/plugin.json}; name=${p#plugins/}
  version=$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$manifest" | head -1)
  [ -n "$version" ] || { bad "$manifest has no version"; continue; }
  # 1. The change notes have a section for this version, and it is the newest one.
  log="$p/CHANGELOG.md"
  if [ ! -f "$log" ]; then bad "$log is missing"
  else
    first=$(grep -m1 '^## ' "$log" | sed 's/^## *//; s/[[:space:]].*//')
    grep -q "^## $(sed 's/\./\\./g' <<< "$version")\([[:space:]]\|$\)" "$log" || bad "$log has no section '## $version' for the version in plugin.json"
    [ "$first" = "$version" ] || bad "$log starts with version '$first', but plugin.json says $version (newest first)"
  fi
  # 2. A change to what the plugin ships comes with a line in the change notes.
  if [ -n "$changed" ]; then
    shipped=$(grep -E "^$p/(skills|commands|hooks|\.claude-plugin)/" <<< "$changed" | head -5)
    if [ -n "$shipped" ] && ! grep -qxF "$log" <<< "$changed"; then
      bad "$name: these files changed but $log did not. Add a line that says what changed:"; sed 's/^/  /' <<< "$shipped"
    fi
  fi
  # 3. The commands: each one is named in every README, and a stated number of commands is the real number.
  count=0
  for c in "$p"/commands/*.md; do
    [ -f "$c" ] || continue; count=$((count + 1)); cmd="/$name:$(basename "$c" .md)"
    for doc in "$p/README.md" "$p"/i18n/README.*.md; do
      [ -f "$doc" ] || continue
      grep -qF -- "$cmd\`" "$doc" || bad "$doc does not name the command $cmd"
    done
  done
  for doc in "$p/README.md" "$p/SETUP.md"; do
    [ -f "$doc" ] || continue
    for said in $(grep -oiE "\b([0-9]+|${words// /|}) commands\b" "$doc" | awk '{print tolower($1)}' | sort -u); do
      num=$said; i=0; for w in $words; do [ "$w" != "$said" ] || num=$i; i=$((i + 1)); done
      [ "$num" = "$count" ] || bad "$doc says '$said commands', but $p/commands has $count"
    done
  done
done
[ "$found" = 1 ] || bad "no plugin found under $root/plugins"
[ "$fail" = 0 ] && echo "docs-check: ok"
exit $fail
