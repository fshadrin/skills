#!/usr/bin/env bash
# Tests docs-check.sh on a throwaway copy of this repository's plugin documents: each mistake it is for must fail it.
# Run: bash .github/scripts/docs-check-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd); src=$(cd "$here/../.." && pwd); T=$(mktemp -d); fail=0; n=0
p=plugins/codex-handoff; mkdir -p "$T/$p/skills"
cp -r "$src/$p/.claude-plugin" "$src/$p/commands" "$src/$p/i18n" "$src/$p/README.md" "$src/$p/SETUP.md" "$src/$p/CHANGELOG.md" "$T/$p/"; echo x > "$T/$p/skills/s.md"
cd "$T" && git init -q . && git add -A && git -c user.name=t -c user.email=t@t commit -q -m base && git branch base
run() { out=$(DOCS_CHECK_ROOT="$T" bash "$here/docs-check.sh" "$@" 2>&1); got=$?; }
ok() { n=$((n+1)); run "${@:2}"; [ "$got" = 0 ] || { echo "FAIL: $1 -> $got $out"; fail=1; }; }
no() { n=$((n+1)); run "${@:3}"; { [ "$got" = 1 ] && grep -qF -- "$2" <<< "$out"; } || { echo "FAIL: $1 -> $got $out"; fail=1; }; }
back() { git -C "$T" reset -q --hard base; git -C "$T" clean -qfd; }
commit() { git -C "$T" add -A; git -C "$T" -c user.name=t -c user.email=t@t commit -q -m change; }
ok "the documents as they are"; ok "the same, compared with a base" base
echo x > "$p/commands/extra.md"; many=$(ls "$p"/commands/*.md | wc -l | tr -d " ")
no "one more command that no document names" "does not name the command /codex-handoff:extra"
no "and the stated number is now wrong" "commands', but $p/commands has $many"; back
sed -i.bak 's/"version": *"[^"]*"/"version": "99.0.0"/' "$p/.claude-plugin/plugin.json"; rm "$p/.claude-plugin/plugin.json.bak"
no "a version with no change notes" "has no section '## 99.0.0'"
printf '# Changes\n\n## 99.0.0 (today)\n\n- New.\n\n' > "$T/new"; sed 1d "$p/CHANGELOG.md" >> "$T/new"; mv "$T/new" "$p/CHANGELOG.md"
ok "the version with its section on top"; back
echo y >> "$p/skills/s.md"; commit
no "a changed skill without a line in the change notes" "CHANGELOG.md did not" base
ok "the same with no base to compare with"
echo "- y" >> "$p/CHANGELOG.md"; commit; ok "the changed skill with a line in the change notes" base; back
echo y >> "$p/README.md"; commit; ok "a change to a README alone needs no change note" base; back
rm "$p/CHANGELOG.md"; no "no change notes file" "CHANGELOG.md is missing"
cd /; rm -rf "$T"; echo "docs-check-test: $n checks, fail=$fail"; exit $fail
