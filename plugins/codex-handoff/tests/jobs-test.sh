#!/usr/bin/env bash
# Offline: bash plugins/codex-handoff/tests/jobs-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
t=$(mktemp -d "${TMPDIR:-/tmp}/jobs.XXXXXXXX")
posix=$(cd "$t" && pwd -P)
t=$(cd "$t" && { pwd -W 2>/dev/null || pwd -P; })
trap 'rc=$?; if [ "$rc" != 0 ]; then echo "Failed near $last"; tail -n 8 "$t/calls" "$t/log" "$t"/h/jobs/*/jobs.csv 2>/dev/null || :; fi; rm -rf "$t"' EXIT
last=start
export TMPDIR="$t" CODEX_HANDOFF_HOME="$t/h" CODEX_HOME="$t/c" STUB="$t" CX_LOW_OK=unsafe
export GIT_ALLOW_PROTOCOL=file GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset CODEX_HANDOFF_WORKTREES
mkdir "$t/c" "$t/bin"
# Keep the Windows child process environment small on development machines.
case "$(uname -s)" in
  MINGW*|MSYS*) PATH="$(dirname "$(command -v git)"):/usr/bin:/bin:/c/Windows/System32" ;;
esac
export PATH="$posix/bin:$PATH"
cp "$here/../skills/codex-handoff/jobs.sh" "$t/jobs.sh"
# Compress only the clock in a private copy for timeout and crash recovery.
sed -e 's/sleep 90;/sleep 1;/' -e 's/{minutes}\*60/{minutes}*2/g' "$t/jobs.sh" > "$t/fast.sh"
h=$t/h root=$t/h/jobs a=$t/h/jobs/a r="$t/a & b's"
j() { bash "$t/jobs.sh" "$@"; }
fast() { bash "$t/fast.sh" run; }
group() { last=$1; echo "Testing $last"; }
reject() { if j "$@" > "$t/log" 2>&1; then echo "Accepted $*"; exit 1; fi; test -s "$t/log"; }
init() {
  git -c init.defaultBranch=trunk init -q "$1"
  git -C "$1" config core.autocrlf false
  git -C "$1" config user.name tester
  git -C "$1" config user.email test@example.com
}
commit() { git -C "$1" add -A; git -C "$1" -c core.hooksPath= commit -qm base; }
add() {
  { printf 'Kind: %s\nWhy: test %s\n' "${3:-build}" "$2"
    if [ -n "${4:-}" ]; then echo "After: $4"; fi
    printf 'Effort: medium\n---\nThe goal is %s\n' "$2"
    if [ "${3:-build}" = build ]; then echo 'Answer each: 1-3, C1-C2'; fi
  } > "$t/$2.md"
  j add "$1" "$t/$2.md" > "$t/log"
}
has() { grep -Fq "$2" "$1" || { echo "Missing $2 in $1"; exit 1; }; }
result() { has "$root/$1/jobs.csv" ",$2,$3,"; }
settings() {
  { head -n 1 "$root/$1/settings"
    printf 'on: yes\nuntil: 61\nminutes: 1\nrepairs: %s\nsetup: %s\ncheck: %s\n' "${4:-2}" "${3:-}" "${2:-}"
  } > "$t/settings"
  mv "$t/settings" "$root/$1/settings"
}

cat > "$t/cx.sh" <<'CX'
set -eu
[ "$CX_CLAUDE" = none ] && [ "$CX_PIN" = 1 ] && [ -z "${CX_LOW_OK+x}" ] || exit 80
if [ "$1" = may-start ]; then
  echo "gate $2" >> "$STUB/calls"
  if [ -e "$STUB/race" ]; then sleep 0.25; echo no; exit 1; fi
  echo yes; exit
fi
mode=$1 run=$2 name=$3 work=$4 key=${2##*/}
echo "$key $mode $name ${5:-none} $CX_UNTIL $CX_EFFORT" >> "$STUB/calls"
[ -s "$run/$name-brief.md" ]
[ "$(grep -ci '^Answer each:' "$run/$name-brief.md" || :)" -le 1 ]
if [ -f "$STUB/stop" ]; then
  read -r match code < "$STUB/stop"
  if [ "$match" = "$name" ]; then
    rm "$STUB/stop"
    if [ "$code" = kill ]; then
      [ "$mode" = read ] || echo half > "$work/half"
      kill -KILL "$PPID"
      exit 1
    fi
    if [ "$code:$mode" = 3:build ]; then echo partial >> "$work/file"; fi
    exit "$code"
  fi
fi
case "$mode" in
  build) echo "$key" > "$work/$key.txt"
         if [ "$key" = a-secret ]; then echo secret > "$work/credentials-prod.json"; fi ;;
  fix) [ "$5" = "sid-$key" ]; echo repaired >> "$work/$key.txt" ;;
esac
case "$name:$key" in
  review-1:a-2|review-1:a-cutfix|review-1:a-recheck) echo 'F1: bad'; echo 'RESULT found=1' ;;
  review-1:a-mute) echo 'RESULT found=0'; echo 'no final verdict' ;;
  review-1*) echo '**RESULT found=0**' ;;
  review-*) echo 'RESULT open=0' ;;
  disprove*:b-wrong) echo 'RESULT found=2' ;;
  disprove*) echo 'RESULT found=0' ;;
  *) echo 'an answer'; echo 'Answer each: a stray line' ;;
esac > "$run/$name.md"
echo "exit=0 finished=yes effort=medium session=sid-$key tokens=100"
if [ "$key:$mode" = a-missing:build ]; then echo 'cx: answers: 1 of 2 points done. LOOK AT THESE FIRST, before any review: no answer: 2'; fi
if [ "$key:$mode" = a-unfinished:build ]; then echo 'cx: answers: 0 of 1 points done. LOOK AT THESE FIRST, before any review: not done: 1'; fi
CX
cat > "$t/bin/codex" <<'SANDBOX'
#!/usr/bin/env bash
set -eu
[ "$1 $2 $3 $4 $6 $7 $8" = 'sandbox -P :workspace -C -- bash -c' ]
cd "$5"
[ -d "$TMPDIR" ]
echo "$TMPDIR" >> "$STUB/sandbox"
case "$9" in
  *'$(touch /tmp/x)'*) echo 'saw literal' >> "$STUB/literal"; exit 1 ;;
esac
exec bash -c "$9"
SANDBOX
chmod +x "$t/bin/codex"
group "registration, hooks, settings and brief validation"
j run
j status
[ ! -e "$root" ]
init "$r"
reject on "$r" a
mkdir "$r/sub"
printf 'base\n' > "$r/file"
commit "$r"
original=$(git -C "$r" rev-parse HEAD)
reject on "$r/sub" a
reject on "$r" Bad
for hook in post-checkout pre-commit; do
  printf '#!/bin/sh\necho hook >> "$STUB/hook"\n' > "$r/.git/hooks/$hook"
  chmod +x "$r/.git/hooks/$hook"
done
printf 'staged\r\n' > "$r/file"
git -C "$r" add file
printf 'dirty\000bytes\r\n' > "$r/file"
echo unrelated > "$r/notes"
cp "$r/file" "$t/dirty"; cp "$r/.git/index" "$t/index"
j on "$r" a > "$t/log"
has "$t/log" "$original"
has "$t/log" 'Uncommitted'
has "$a/settings" 'until: 70'
has "$root/settings" 'mindisk: 10'
echo 'mindisk: 0' > "$root/settings"
settings a '$(touch /tmp/x)'
j off a
j on "$r" a > "$t/log"
has "$a/settings" '$(touch /tmp/x)'
for header in 'Kind: other' 'Kind: build' 'Kind: read\nAfter: ghost' 'Kind: read\nAfter: bad' 'Kind: read\nEffort: low'; do
  printf '%b\nWhy: test\n---\nBody\n' "$header" > "$t/bad.md"
  reject add a "$t/bad.md"
done
printf 'Kind: build\nWhy: test\n---\nAnswer each: 1\n**Answer each:** 2\n' > "$t/bad.md"
reject add a "$t/bad.md"
git -C "$r" branch cx/a-bad
printf 'Kind: read\nWhy: test\n---\nBody\n' > "$t/bad.md"
reject add a "$t/bad.md"
has "$t/log" 'used before'
add a 10
reject add a "$t/10.md"
group "an unsafe worktree override is blocked before starting"
CODEX_HANDOFF_WORKTREES="$r" j run
test -f "$a/todo/10.md"
[ ! -e "$r/a-10" ]
[ ! -e "$h/runs/a-10" ]
j status > "$t/log"
has "$t/log" 'outside the repository'

group "twenty simultaneous pairs"
touch "$t/race"
i=0
while [ "$i" -lt 20 ]; do
  bash "$t/jobs.sh" run 2>> "$t/log" & p=$!
  bash "$t/jobs.sh" run 2>> "$t/log" & q=$!
  wait "$p"; wait "$q"
  i=$((i+1))
  [ "$(grep -c '^gate 61$' "$t/calls")" = "$i" ]
done
rm "$t/race"
group "turns, setup, baseline launch failure, build, fix and disproof"
add a 2
j on "$r" b > "$t/log"
add b look read
add b wrong read
settings a '$(touch /tmp/x)' 'echo setup >> "$STUB/setup"'
j run
[ "$(awk '$3=="make"{print $1}' "$t/calls" | tr '\n' ' ')" = 'a-2 b-look a-10 b-wrong ' ]
[ "$(wc -l < "$t/setup")" -eq 2 ]
[ "$(wc -l < "$t/literal")" -eq 2 ]
result a 2 'build,"ok, check not usable",1,0,1,not usable'
result b look 'read,ok,0,0'
result b wrong 'read,wrong claims,2,2'
has "$t/calls" 'a-2 build make none 61 medium'
has "$t/calls" 'a-2 fix fix-1 sid-a-2 84 medium'
has "$h/runs/b-look/disprove-brief.md" 'an answer'
has "$h/runs/b-look/disprove-brief.md" 'The goal is look'
[ "$(grep -ci '^Answer each:' "$h/runs/b-look/disprove-brief.md" || :)" -eq 0 ]
tip=$(git -C "$r" rev-parse cx/a-2)
has "$h/runs/a-2/review-2-brief.md" "$tip"
has "$a/REPORT.md" "$tip"
[ ! -e "$t/hook" ]
j off b

group "checks, timeouts, answer warnings and two failures"
settings a 'echo output > test-output.log; ln -s nowhere test-link; echo baseline-broken; exit 1'
add a baseline
j run
result a baseline 'build,"ok, check not usable"'
has "$a/out/baseline/check-tail.txt" baseline-broken
has "$a/out/baseline/baseline-files/test-output.log" output
[ ! -e "$h/worktrees/a-baseline/test-link" ] && [ ! -L "$h/worktrees/a-baseline/test-link" ]
if git -C "$r" cat-file -e cx/a-baseline:test-output.log 2>/dev/null; then exit 1; fi
settings a 'if test -e a-repair.txt && ! grep -q repaired a-repair.txt; then for ((i=1;i<=80;i++)); do echo "failure $i"; done; exit 1; fi'
add a repair
add a dependent read repair
j run
result a repair 'build,ok,0,0,1,passed'
has "$h/runs/a-repair/fix-1-brief.md" 'failure 21'
if grep -qx 'failure 20' "$h/runs/a-repair/fix-1-brief.md"; then exit 1; fi
has "$h/runs/a-dependent/base.txt" "$(git -C "$r" rev-parse cx/a-repair)"
[ "$(sort -u "$t/sandbox" | wc -l)" -eq "$(wc -l < "$t/sandbox")" ]
settings a 'while :; do sleep 5; done'
add a forever
fast
result a forever 'build,"ok, check not usable"'
settings a 'if test -e a-recheck.txt && ! grep -q repaired a-recheck.txt; then sleep 8; fi'
add a recheck
fast
test -f "$a/out/recheck/check-2.txt"
result a recheck 'build,ok,1,0,1,passed'
settings a 'if test -e a-fails.txt; then echo assertion; exit 124; fi' '' 0
add a fails
add a mute
add a blocked-child read fails
j run
result a fails 'build,check failed'
has "$a/out/fails/check-tail.txt" assertion
result a mute 'build,not reviewed'
# One failed its check and one was not reviewed: no two in a row that could not be done.
[ ! -e "$a/STOP" ]
j status > "$t/log"
has "$t/log" 'needs ok or looked kept'
j looked a fails kept 'useful, manually'
j status > "$t/log"
has "$t/log" 'todo blocked-child: ready for run'
j report a > "$t/log"
if grep -q '^## fails:' "$t/log"; then exit 1; fi
has "$t/log" '## mute:'
has "$a/jobs.csv" 'kept,useful  manually'
j run
has "$h/runs/a-blocked-child/base.txt" "$(git -C "$r" rev-parse cx/a-fails)"
settings a '' 'exit 9'
add a setup
add a setup-b
add a setup-c
j run
has "$a/STOP" 'two jobs'
test -f "$a/todo/setup-c.md"
result a setup 'build,setup failed'
if grep -q '^a-setup ' "$t/calls"; then exit 1; fi
settings a
j resume a
j again a setup
j run
result a setup-c 'build,ok'
result a setup-2 'build,ok'
add a missing
add a secret
j run
result a missing 'build,answers missing'
result a secret 'build,not saved'
[ "$(git -C "$r" rev-parse cx/a-secret)" = "$original" ]
j resume a
add a unfinished
j run
result a unfinished 'build,not done'

group "usage stops, paused projects, unknown disk and settings"
add a hold
j pause
j run
[ -e "$a/todo/hold.md" ]
j resume
j pause a
j run
[ -e "$a/todo/hold.md" ]
j resume a
echo 'until: 85' >> "$a/settings"
j run
j status > "$t/log"
has "$t/log" until
settings a
echo 'unknown: bad' >> "$a/settings"
j on "$r" b > "$t/log"
add b free read
j run
result b free 'read,ok'
[ -e "$a/todo/hold.md" ]
settings a
echo 'mindisk: 999999999' > "$root/settings"
j run
[ -e "$a/todo/hold.md" ]
echo 'mindisk: 0' > "$root/settings"
CODEX_HOME="$t/absent/home" j run
[ -e "$a/todo/hold.md" ]
group "limit after partial builder edits"
echo 'make 3' > "$t/stop"
j run
test -f "$root/STOP"
has "$h/worktrees/a-hold/file" partial
j resume
echo 'make-try-2 5' > "$t/stop"
j run
[ -e "$a/doing/hold.md" ]
echo 'review-1 3' > "$t/stop"
j run
has "$root/STOP" 'Codex limit'
j resume
j run
result a hold 'build,ok'
git -C "$r" show cx/a-hold:file | grep -qx partial
has "$t/calls" 'a-hold build make-try-2 none 61'
has "$t/calls" 'a-hold read review-1-try-2 none 84'
add a moved
echo 'review-1 5' > "$t/stop"
j run
git -C "$h/worktrees/a-moved" -c core.hooksPath= checkout -q --detach
j run
result a moved 'build,work folder changed'
j resume a

group "runner killed in build, review, repair and between stages"
# Kill the actual worker. Age its abandoned heartbeat without changing state.
crash() {
  if bash "$t/jobs.sh" run; then echo 'expected killed runner'; exit 1; fi
  test -s "$root/lock"
  perl -e 'utime time-700,time-700,$ARGV[0] or die $!' "$root/lock"
  fast
}
for spec in 'cutbuild make' 'cutreview review-1' 'cutfix fix-1'; do
  set -- $spec
  add a "$1"
  echo "$2 kill" > "$t/stop"
  crash
  if [ "$1" = cutreview ]; then
    result a cutreview 'build,ok'
    has "$t/calls" 'a-cutreview read review-1-try-2'
  else
    result a "$1" 'build,cut off'
    test -s "$h/worktrees/a-$1/half"
    has "$a/REPORT.md" "cx/a-$1"
  fi
  [ "$(grep -c "^a-$1 [a-z]* $2 " "$t/calls")" -eq 1 ]
done
# Stop immediately after the durable transition, before review starts.
add a between
sed '/^    writefile(".*out}\/state", encode_json/a\
    kill 9, $$ if $stage eq "review" && !$j->{active};
' "$t/jobs.sh" > "$t/between.sh"
mv "$t/jobs.sh" "$t/normal.sh"
mv "$t/between.sh" "$t/jobs.sh"
crash
mv "$t/normal.sh" "$t/jobs.sh"
result a between 'build,ok'
[ "$(grep -c '^a-between build' "$t/calls")" -eq 1 ]
[ "$(grep -c '^a-between read' "$t/calls")" -eq 1 ]

group "crash after prepare publication and after branch update"
add a journal
sed '/^    move(".*todo.*doing/i\
    kill 9, $$;
' "$t/jobs.sh" > "$t/interrupt.sh"
mv "$t/jobs.sh" "$t/normal.sh"
mv "$t/interrupt.sh" "$t/jobs.sh"
crash
mv "$t/normal.sh" "$t/jobs.sh"
result a journal 'build,ok'
add a saved
sed '/^    git(.*update-ref.*branch moved/a\
    kill 9, $$;
' "$t/jobs.sh" > "$t/interrupt.sh"
mv "$t/jobs.sh" "$t/normal.sh"
mv "$t/interrupt.sh" "$t/jobs.sh"
crash
mv "$t/normal.sh" "$t/jobs.sh"
result a saved 'build,ok'
[ "$(grep -c '^a-saved build' "$t/calls")" -eq 1 ]
[ "$(git -C "$r" rev-list --count "$original..cx/a-saved")" = 1 ]
has "$h/runs/a-saved/review-1-brief.md" "$(git -C "$r" rev-parse cx/a-saved)"

add a unsaved
sed '/^    git(.*update-ref.*branch moved/i\
    kill 9, $$;
' "$t/jobs.sh" > "$t/interrupt.sh"
mv "$t/jobs.sh" "$t/normal.sh"
mv "$t/interrupt.sh" "$t/jobs.sh"
if bash "$t/jobs.sh" run; then echo 'expected killed runner'; exit 1; fi
mv "$t/normal.sh" "$t/jobs.sh"
echo late >> "$h/worktrees/a-unsaved/a-unsaved.txt"
perl -e 'utime time-700,time-700,$ARGV[0] or die $!' "$root/lock"
fast
result a unsaved 'build,ok'
git -C "$r" show cx/a-unsaved:a-unsaved.txt | grep -qx late

group "cross-project job keys"
j on "$r" a-b > "$t/log"
add a b-job read
cp "$t/b-job.md" "$t/job.md"
reject add a-b "$t/job.md"
has "$t/log" 'used before'
j off a-b
j run
result a b-job 'read,ok'

group "local origin on trunk, unavailable origin, secrets and unchanged checkout"
init "$t/remote"
echo remote > "$t/remote/remote"
commit "$t/remote"
reject on "$t/remote" a
git -C "$r" remote add origin "$t/remote"
j on "$r" a > "$t/log"
has "$t/log" "$(git -C "$t/remote" rev-parse HEAD)"
add a trunk read
j run
has "$h/runs/a-trunk/base.txt" "$(git -C "$t/remote" rev-parse HEAD)"
test -e "$h/worktrees/a-trunk/remote"
add a blocked read
git -C "$r" remote set-url origin "$t/unreachable"
j run
j status > "$t/log"
has "$t/log" 'cannot reach origin'
git -C "$r" remote set-url origin "$t/remote"
echo secret > "$t/remote/.env.live"
commit "$t/remote"
j run
test -e "$a/todo/blocked.md"
[ ! -e "$h/worktrees/a-blocked" ]
j status > "$t/log"
has "$t/log" '.env.live'
cmp "$t/dirty" "$r/file"
cmp "$t/index" "$r/.git/index"
[ "$(cat "$r/notes")" = unrelated ]
[ "$(git -C "$r" rev-parse HEAD)" = "$original" ]
[ ! -e "$t/hook" ]
group "publication refuses a busy lock or failed write"
perl -MFcntl=:flock -e 'open my $f, ">>", $ARGV[0] or die; flock $f, LOCK_EX or die;
  open my $s, ">", $ARGV[1] or die; close $s; sleep 10' "$root/.writer" "$t/locked" &
pid=$!
while [ ! -f "$t/locked" ]; do kill -0 "$pid"; sleep 0.05; done
reject looked a mute partly
has "$t/log" 'not done'
kill "$pid"; wait "$pid" || :
mkdir "$root/STOP"
reject pause
has "$t/log" 'cannot rename'
echo "All jobs tests passed in $SECONDS seconds"
