#!/usr/bin/env bash
# Tags and releases every plugin whose version in plugin.json has no tag yet. Safe to run again: a version that
# already has its tag is left alone. Tag: <plugin>-v<version>. Notes: that version's section of the plugin's CHANGELOG.md.
# Run by .github/workflows/release.yml on main. RELEASE_DRY_RUN=1 only prints what it would do.
set -eu
cd "$(dirname "$0")/../.."
sha=$(git rev-parse HEAD); made=0  # the checked-out commit: after a test run, GITHUB_SHA is the newest one on main
for manifest in plugins/*/.claude-plugin/plugin.json; do
  [ -f "$manifest" ] || continue
  p=${manifest%/.claude-plugin/plugin.json}; name=${p#plugins/}
  version=$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$manifest" | head -1)
  [ -n "$version" ] || { echo "release: $manifest has no version"; exit 1; }
  tag="$name-v$version"
  rc=0; git ls-remote --exit-code --tags origin "refs/tags/$tag" > /dev/null 2>&1 || rc=$?
  if [ "$rc" = 0 ]; then echo "release: $tag exists, nothing to do"; continue; fi
  [ "$rc" = 2 ] || { echo "release: could not ask the repository whether $tag exists"; exit 1; }
  notes=$(mktemp)
  awk -v v="$version" '/^## / { on = ($2 == v); next } on' "$p/CHANGELOG.md" 2>/dev/null | sed -e '/./,$!d' > "$notes"
  [ -s "$notes" ] || { echo "release: $p/CHANGELOG.md has no notes under '## $version', so $tag is not released"; exit 1; }
  if [ -n "${RELEASE_DRY_RUN:-}" ]; then echo "release: would create $tag at $sha with these notes:"; cat "$notes"
  else gh release create "$tag" --target "$sha" --title "$name $version" --notes-file "$notes"; echo "release: created $tag at $sha"; fi
  rm -f "$notes"; made=$((made + 1))
done
echo "release: $made new"
