#!/usr/bin/env bash
# No user records or live services. All Git writes are confined to the fixture.
set -eu
unset CDPATH DAILY_REVIEW_PROJECT GIT_DIR GIT_WORK_TREE
src=$(cd -P "$(dirname "$0")/../.." && pwd -P)
T=$(mktemp -d "${TMPDIR:-/tmp}/try-test.XXXXXXXX")
trap 'rm -rf -- "$T"' EXIT
export HOME="$T/home" USERPROFILE="$T/home" REAL_TRY_OUT="$T/private results"
export DAILY_REVIEW_HOME="$HOME/daily-review" CODEX_HANDOFF_HOME="$HOME/codex-handoff"
export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex"
export CLAUDE_ENV_FILE="$HOME/env" CODEX_HANDOFF_WORKTREES="$HOME/no-worktrees"
export GIT_CONFIG_NOSYSTEM=1 GIT_NO_LAZY_FETCH=1
project="$T/a project"
D="$DAILY_REVIEW_HOME/a project"
C=$CODEX_HANDOFF_HOME
mkdir -p "$project" "$D/facts" "$CLAUDE_CONFIG_DIR/projects" "$CODEX_HOME/sessions" "$C/runs" "$T/bin"
# Even when TMPDIR is itself in a worktree, collect must see only this project.
git init -q "$project"
git -C "$project" config core.autocrlf false
(cd "$project" && pwd -P) > "$D/project-root"
for file in notes.md lessons.md decisions.md history.csv; do : > "$D/$file"; done
printf '%s,3,1,2,0,0,0,0,0\n' "$(date -u +%Y-%m-%d)" > "$D/metrics.csv"
touch "$project/README.md" "$project/AGENTS.md"
echo original > "$DAILY_REVIEW_HOME/marker"
echo 'claude_plan: sample' > "$C/plans.md"
echo unchanged > "$CLAUDE_ENV_FILE"
export PATH="$T/bin:$(dirname "$(command -v git)"):/usr/bin:/bin"
cat > "$T/bin/claude" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  'plugin list --json') echo '[{"id":"builtin@demo","enabled":true,"version":"one"},{"id":"synced@demo","enabled":true,"version":"two","installPath":""}]' ;;
  'plugin list') printf 'builtin@demo\n  Version: one\nsynced@demo\n  Version: two\n' ;;
  --version) echo sample ;;
  *) exit 1 ;;
esac
FAKE
cat > "$T/bin/codex" <<'FAKE'
#!/usr/bin/env bash
# Startup writes even for --version.
mkdir -p "$CODEX_HOME/tmp/arg0" && touch "$CODEX_HOME/tmp/arg0/lock" || exit 1
case "$*" in
  --version) echo sample ;;
  *) echo unexpected > "$HOME/unexpected"; exit 1 ;;
esac
FAKE
printf '#!/bin/sh\necho sample\n' > "$T/bin/gh"
# Keep restart-check off the host process list.
printf '#!/bin/sh\necho "1 sample"\n' > "$T/bin/ps"
cp "$T/bin/ps" "$T/bin/powershell.exe"
chmod +x "$T/bin/"*
cd "$T"
fail() { echo "FAIL: $*" >&2; cat "$T/log" >&2; exit 1; }
run() {
  local want=$1 got=0
  shift
  bash "$script" "$@" > "$T/log" 2>&1 || got=$?
  [ "$got" = "$want" ] || fail "wanted exit $want, got $got"
}
has() { grep -Fq -- "$1" "$T/log" || fail "expected $1"; }
results() {
  dir=$(sed -n 's/^Results (private): //p' "$T/log")
  [ -f "$dir/summary" ] && [ ! -e "$dir/copies" ] || fail "results or cleanup"
  cmp "$dir/before" "$dir/after" || fail "record metadata"
}
# A linked checkout must reject the main tree and shared Git directory before
# attempting extraction. Use throwaway paths even if the guard regresses.
mini=$T/mini
linked=$T/linked
p=$mini/plugins/codex-handoff
mkdir -p "$mini/.github/scripts" "$p/hooks" "$p/skills/codex-handoff"
cp "$src/.github/scripts/real-try.sh" "$mini/.github/scripts/"
git init -q "$mini"
git -C "$mini" config core.autocrlf false
save() {
  git -C "$mini" add -A
  git -C "$mini" -c user.name=test -c user.email=test@example.invalid commit -qm "$1"
  git -C "$mini" rev-parse HEAD
}
echo 'echo "CI runs: 3, failed: 0."' > "$p/hooks/session-line.sh"
cat > "$p/skills/codex-handoff/cx.sh" <<'FAKE'
case "$1" in
  plans) echo 'CI runs: 1, failed: 1.' ;;
  account) echo 'CI runs: 2, failed: 2.' ;;
  restart-check) [ -f "$CODEX_HANDOFF_HOME/runs/sample/step201-run.txt" ] && echo newest
    [ ! -f "$CODEX_HANDOFF_HOME/runs/sample/step001-run.txt" ] || echo oldest ;;
esac
FAKE
save baseline >/dev/null
git -C "$mini" worktree add -q --detach "$linked" HEAD
script=$linked/.github/scripts/real-try.sh
for target in "$mini/.github" "$mini/.git"; do
  REAL_TRY_OUT="$target" run 2 codex-handoff HEAD absent
  has 'outside the repository'
done
for target in "$T/absent/.codex" "$T/absent/.claude/reports"; do
  HOME="$T/absent" CODEX_HOME= CLAUDE_CONFIG_DIR= REAL_TRY_OUT="$target" run 2 codex-handoff HEAD absent
  has 'outside the records'
  [ ! -e "$T/absent" ] || fail "created a protected directory"
done

mkdir -p "$T/sample/runs/sample"
perl -e 'for (1..201) {
  my $p = sprintf "%s/step%03d-run.txt", $ARGV[0], $_;
  open my $h, ">", $p or die $!; close $h;
  utime 1, time()-202+$_, $p or die $!;
}' "$T/sample/runs/sample"
cat >> "$linked/plugins/codex-handoff/skills/codex-handoff/cx.sh" <<'FAKE'
case "$1" in
  limits) echo '  1 newer session file(s) could not be read to the end (a compressed file needs the zstd program), so this may not be the newest record' ;;
  findings) echo '  - No failed or cancelled job reported.' ;;
esac
FAKE
sed -e 's/failed: 1/failed: 0/' -e 's/failed: 2/failed: 1/' \
  "$linked/plugins/codex-handoff/skills/codex-handoff/cx.sh" > "$T/new"
cp "$T/new" "$linked/plugins/codex-handoff/skills/codex-handoff/cx.sh"
echo 'echo "CI runs: 3, test failed: 0. Smoke test"' > "$linked/plugins/codex-handoff/hooks/session-line.sh"
CODEX_HANDOFF_HOME="$T/sample" run 1 codex-handoff checkout HEAD
results
has 'limits: WORSE (old 0, new 0)'
has 'hooks/session-line.sh: WORSE (old 0, new 0)'
for cmd in plans account findings; do has "$cmd: DIFFERENT (old 0, new 0)"; done
has '1 extra runs'
[ "$(cat "$dir/restart-check.new")" = newest ] || fail "wrong end of the run sample"
echo "Results guards, warning verdicts and newest 200 runs verified"

script="$src/.github/scripts/real-try.sh"
old=daily-review-v0.3.4; bad=9edda13; repaired=2eeb3bf
history=yes
for ref in "$old" "$bad" "$repaired"; do
  git -C "$src" cat-file -e "$ref:plugins/daily-review/skills/daily-review/dr.sh" 2>/dev/null || history=no
done
if [ "$history" = no ]; then
  echo "History absent, using a miniature daily-review repository"
  p=$mini/plugins/daily-review
  mkdir -p "$p/hooks" "$p/skills/daily-review"
  script=$mini/.github/scripts/real-try.sh
  echo 'echo hook' > "$p/hooks/session-line.sh"
  dr=$p/skills/daily-review/dr.sh
  echo 'echo ok' > "$dr"
  old=$(save baseline)
  cat > "$dr" <<'FAKE'
case "$1" in
  tools|collect)
    if claude plugin list --json | grep -q '"installPath":""'; then
      echo "Claude plugin list unavailable."
      [ "$1" = collect ] || exit 2
    fi ;;
esac
FAKE
  bad=$(save broken)
  echo 'echo repaired' > "$dr"
  repaired=$(save repaired)
else
  echo "Using the released, broken and repaired daily-review revisions"
fi
cp -Rp "$HOME" "$T/original"
REAL_TRY_OUT="${script%/.github/scripts/*}/.github" run 2 daily-review "$bad" "$old"
has 'outside the repository'
run 1 daily-review "$bad" "$old" --in "$project"
has 'tools: WORSE (old 0, new 2'
has 'collect: WORSE (old 0, new 0'
has '+Claude plugin list unavailable.'
results
grep -q marker "$dir/before" || fail "missing record metadata"
run 0 daily-review --in "$project" "$repaired" "$old"
results
for cmd in status pending weekly collect tools hooks/session-line.sh; do
  grep -Eq "^$cmd: (SAME|DIFFERENT) [(]old 0, new 0" "$T/log" || fail "$cmd did not work"
done
if grep -qi 'plugin list unavailable' "$dir/collect.new"; then fail "repair not exercised"; fi
diff -r "$T/original" "$HOME" || fail "daily-review changed the home"
echo "daily-review: regression caught, repair clean, results outside repository, records unchanged"

# Exercise the actual checkout too. findings without counts must only give usage.
script="$src/.github/scripts/real-try.sh"
for n in {1..42}; do mkdir "$C/runs/task$n"; done
mkdir "$C/runs/recent"
echo 'read sample' > "$C/runs/recent/example-run.txt"
echo 0 > "$C/runs/recent/example-exit.txt"
echo private > "$C/runs/recent/example.jsonl"
touch -t 200001010000 "$C"/runs/task*
cp -Rp "$HOME" "$T/cx-original"
tag=$(git -C "$src" tag --list 'codex-handoff-v[0-9]*' --sort=-version:refname | sed -n '1p')
if [ -n "$tag" ] && [ "$(git -C "$src" rev-parse "$tag^{commit}")" = "$(git -C "$src" rev-parse HEAD)" ]; then
  run 0 codex-handoff
  has "old $tag, new checkout"
else
  run 0 codex-handoff checkout HEAD
fi
results
has 'left out 3 older folders'
has 'findings: SAME (old 2, new 2; error in both)'
for cmd in plans account restart-check hooks/session-line.sh limits; do
  has "$cmd: SAME (old 0, new 0)"
done
grep -q recent "$dir/restart-check.new" || fail "recent marker not read"
grep -q 'usage: cx.sh findings' "$dir/findings.new" || fail "wrong shared error"
diff -r "$T/cx-original" "$HOME" || fail "codex-handoff changed the home"
echo "codex-handoff: bounded sample, checkout, shared error and unchanged records verified"
