#!/usr/bin/env bash
# Tests cx.sh with a fake Codex in a throwaway home, so nothing is sent anywhere.
# Run: bash tests/cx-test.sh [unix|cmd] [perl]   (cmd: a Windows codex.cmd; perl: pretend there is no timeout command)
# To run just some groups, put CX_TEST_GROUPS="forecast pace plans" in front.
set -- "$(cd "$(dirname "$0")/.." && pwd)/skills/codex-handoff/cx.sh" "${1:-unix}" "${2:-}"
# Nothing of the user's own setup may leak in: with their codex-handoff folder set, the resume tests would clear a real stop.
unset CX_TEST_WRITE CX_TEST_DELETE CX_TEST_PAUSE NORESUME
unset CODEX_HOME CODEX_HANDOFF_HOME CODEX_HANDOFF_WORKTREES CX_EFFORT CX_MODEL CX_ROUNDS CX_EXTRA_ROUND CX_LOW_OK CX_BUDGET CX_LEAD CX_CLAUDE
B() { printf 'brief\nAnswer each: none\n'; }  # a brief whose report has no fixed form

# Each group has a private home, Git repository and fake Codex. Keep sequences
# that inspect earlier runs together. Start the expensive groups first.
groups="access stops plans transfer resets pace forecast choice answers hooks starts paths records accounts-gaps"
# Keep the real process-list test away from other fake Codex processes.
serial=
if [ "$2" = unix ] && ! (pwd -W) >/dev/null 2>&1; then
  serial=restart
else
  groups="$groups restart"
fi
# The paused sign-in and elapsed-time checks should not compete with other groups.
if [ "$2" = unix ]; then serial="$serial records-gaps regressions deadline"; fi
if [ -n "${CX_TEST_GROUPS:-}" ]; then
  chosen=; alone=
  for name in $CX_TEST_GROUPS; do
    case " $groups " in *" $name "*) chosen="$chosen $name" ;; *)
      case " $serial " in *" $name "*) alone="$alone $name" ;; *) echo "Unknown test group: $name" >&2; exit 2 ;; esac ;;
    esac
  done
  groups=$chosen; serial=$alone
fi
root=$(mktemp -d) || exit 1
gitdir=$(dirname "$(command -v git)") || exit 1

group() (
set -e
CX=$1; T=$root/$4; export HOME="$T/home with space"; H="$HOME/codex-handoff"; R="$H/runs/self"; W="$H/worktrees/self"; W2=$W-b
mkdir -p "$T/bin" "$T/plain" "$T/main" "$T/outside" "$R"
# Only system tools and the fake: the real Codex must never run from here.
export PATH="$T/bin:$gitdir:/usr/bin:/bin:/c/Windows/System32"; export A="$T/args" LOGIN="Logged in using ChatGPT"
[ "${3:-}" != perl ] || { printf '#!/bin/sh\nexit 1\n' > "$T/bin/timeout"; chmod +x "$T/bin/timeout"; }
if [ "$2" = unix ]; then cat > "$T/bin/codex" <<'F'
#!/bin/sh
echo "$* key=$CODEX_API_KEY" >> "$A"
if [ "$1" = "${CX_TEST_PAUSE_AT:-login}" ] && [ -n "$CX_TEST_PAUSE" ]; then
  touch "$CX_TEST_PAUSE.ready"
  while [ ! -e "$CX_TEST_PAUSE.go" ]; do sleep 0.1; done
fi
[ "$1 $2" = "login status" ] && { echo "$LOGIN" >&2; [ "$LOGIN" != "Not logged in" ]; exit; }
[ "$1" = --version ] && exit
[ "$SID" = hang ] && { trap '' TERM; sleep 20; sleep 20; }
# LIMITIN=main|backup: only that account is out. NORESUME: failure or exit status on resume.
[ "$LIMITIN" = main ] && [ -n "$CODEX_HOME" ] && LIMITHIT=; [ "$LIMITIN" = backup ] && [ -z "$CODEX_HOME" ] && LIMITHIT=
case "$*" in *" resume "*)
  if [ -n "$NORESUME" ]; then
    id=$SID
    case "$NORESUME" in
      missing) echo "warning: retrying connection" >&2 ;;
      mismatch) id=${SID}2 ;;
      other) echo "stream disconnected" >&2; exit 1 ;;
      started) echo '{"type":"turn.started"}' ;;
      worked) echo kept > work.txt; echo '{"type":"item.completed","item":{"type":"command_execution","exit_code":0}}' ;;
      completed) echo '{"type":"turn.completed"}' ;;
      broken) echo '{"type":' ;;
      event) echo '{"type":"error","message":"no rollout found"}' ;;
      duplicate) echo '{"type":"turn.started","type":"error","message":"no rollout found"}' ;;
      *) exit "$NORESUME" ;;
    esac
    echo "Error: thread/resume: thread/resume failed: no rollout found for thread id $id (code -32600)" >&2
    exit 1
  fi ;;
esac
if [ -n "$LIMITHIT" ]; then
  echo "{\"type\":\"thread.started\",\"thread_id\":\"$SID\"}"
  [ "$NORESUME" != missing ] || echo '{"type":"item.completed","item":{"type":"agent_message","text":"Finished the first check"}}'
  echo "{\"type\":\"turn.failed\",\"error\":{\"message\":\"$LIMITHIT\"}}"; exit 1
fi
[ -n "$NOISE" ] && { echo "warning: usage limit information is unavailable" >&2; echo '{"type":"item.completed","item":{"type":"error","message":"You have hit your usage limit, said a warning"}}'; echo '{"type":"error","message":"stream disconnected"}'; exit 1; }
[ -n "$BURN" ] && echo "$BURNLINE" >> "$BURN"
while [ $# -gt 0 ]; do [ "$1" = -o ] && [ -z "$NOANSWER" ] && printf '%s\n' "${ANSWER:-answer}" > "$2"; [ "$1" = -o ] && [ -n "$STDIN" ] && cat > "$STDIN"; shift; done
[ -n "$WRITES" ] && for f in $WRITES; do echo "$SID $$" >> "$f"; done
[ -z "$CX_TEST_WRITE" ] || printf 'new\n' > "$CX_TEST_WRITE"
[ -z "$CX_TEST_DELETE" ] || rm -- "$CX_TEST_DELETE"
echo "{\"type\":\"thread.started\",\"thread_id\":\"$SID\"}"; echo '{"type":"turn.completed"}'
F
chmod +x "$T/bin/codex"
else printf '%s\r\n' '@echo off' 'echo %*>>"%~dp0..\args"' 'if "%1"=="login" (echo %LOGIN%& exit /b 0)' 'if "%LIMITIN%"=="main" if not "%CODEX_HOME%"=="" set LIMITHIT=' 'if "%LIMITIN%"=="backup" if "%CODEX_HOME%"=="" set LIMITHIT=' 'if not "%LIMITHIT%"=="" (echo {"type":"thread.started","thread_id":"%SID%"}& echo {"type":"turn.failed","error":{"message":"%LIMITHIT%"}}& exit /b 1)' 'echo {"type":"thread.started","thread_id":"%SID%"}' 'echo {"type":"turn.completed"}' 'if "%NOANSWER%"=="" call :w %*' 'exit /b 0' ':w' 'if "%~1"=="" exit /b 0' 'if "%~1"=="-o" goto o' 'shift' 'goto w' ':o' 'echo answer>%2' > "$T/bin/codex.cmd"; fi
case $4 in
  records|restart|deadline) cd "$T/main" ;;
  *)
    cd "$T/main"
    git init -q .
    git config core.autocrlf false
    git -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
    git worktree add -q "$W" -b cx/self
    if [ "$4" = access ] || [ "$4" = starts ]; then git worktree add -q "$W2" -b cx/self-b; fi
    if [ "$4" = access ] || [ "$4" = paths ]; then
      mkdir "$T/x"; git worktree add -q "$T/x/self" -b cx/elsewhere
    fi
esac
for n in a b c d e f g h i j partial -x; do B > "$R/$n-brief.md"; B > "$T/outside/$n-brief.md"; done
set +e; fail=0; n=0
t() { want=$1; desc=$2; why=; shift 2; [ $want = ok ] || { why=$1; shift; }; out=$("$@" 2>&1); got=$?; n=$((n+1)); { [ $want = ok ] && [ $got = 0 ]; } || { [ $want = no ] && [ $got = 2 ] && grep -qF -- "$why" <<< "$out"; } || { echo "FAIL: $desc -> $got $out"; fail=1; }; }
x() { want=$1; desc=$2; why=$3; shift 3; out=$("$@" 2>&1); got=$?; n=$((n+1)); [ $got = $want ] && grep -qF -- "$why" <<< "$out" || { echo "FAIL: $desc -> $got $out"; fail=1; }; }
lim() { x 0 "$1" "$2" bash "$CX" limits; }
pl() { x 0 "$1" "$2" bash "$CX" plans; }
win() { echo "{\"used_percent\":$1,\"window_minutes\":${3:-10080},\"resets_at\":$2}"; }
rec() { echo "{\"timestamp\":\"$1\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"limit_id\":\"${5:-codex}\",\"primary\":$2,\"secondary\":${3:-null},\"credits\":{\"has_credits\":${4:-false},\"unlimited\":false},\"plan_type\":\"plus\",\"rate_limit_reached_type\":${6:-null}}}}"; }
S="$HOME/.codex/sessions/2026/12/18"; now=$(date +%s); day=86400; soon=$((now + 6 * day)); F="$S/rollout-a.jsonl"
for b in q0 q1 q2 q3 q4 q5 q6 q7 q8 q9 s1 s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 review-1 review-2 review-3 review-4 review-5; do B > "$R/$b-brief.md"; done
tok() { echo "{\"timestamp\":\"$1\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"total_token_usage\":{\"input_tokens\":1,\"total_tokens\":$2},\"last_token_usage\":{\"total_tokens\":5}},\"rate_limits\":null}}"; }
good='claude_plan: big\r\nclaude_model: Opus\r\nchatgpt_plan: plus\r\ntighter: codex\r\nbudget: claude-first\r\nlead: Supervisor\r\n'
logged() { n=$((n+1)); tail -${3:-1} "$H/runs-log.csv" | head -1 | grep -q "$2" || { echo "FAIL: $1 -> $(tail -2 "$H/runs-log.csv")"; fail=1; }; }
is() { n=$((n+1)); local d=$1; shift; "$@" >/dev/null 2>&1 || { echo "FAIL: $d"; fail=1; }; }
starts() {
  local count
  count=$(grep -Fc "/$1.md" "$A")
  is "$1: expected $2 Codex starts, saw $count" test "$count" = "$2"
}

# Only the first test exercises a missing model.
if [ "$4" != access ]; then export CX_CLAUDE=n/a SID=builder; fi
# Wait until the first copy has checked the stop and the run name, then let another copy finish.
pause_read() {
  CX_TEST_PAUSE_AT=${2:-login} CX_TEST_PAUSE="$T/$1" bash "$CX" read "$R" "$1" "$W" > "$T/$1.out" 2>&1 & paused=$!
  local i=0
  while [ ! -e "$T/$1.ready" ]; do
    i=$((i+1)); [ "$i" -lt 200 ] && kill -0 "$paused" 2>/dev/null || { echo "FAIL: $1 never reached ${2:-login}"; fail=1; break; }
    sleep 0.1
  done
}
case $4 in
records-gaps)
# A failed first line must not be hidden by later writes. In a new conversation
# fail partway through copying the original brief instead.
echo saved > "$R/a-carry.md"
t no "a carry file reserves the name" "already used" bash "$CX" read "$R" a "$W"
is "no launch with an old carry file" test ! -e "$A"
mkdir -p "$S" "$T/backup"
printf "codex_backup: %s\n" "$T/backup" > "$H/plans.md"
echo '{}' > "$S/rollout-x-same.jsonl"
cat > "$T/broken" <<'F'
echo() {
  case "$SID $*" in "same The work was cut off"*) return 1 ;; esac
  builtin echo "$@"
}
cat() {
  case "$*" in */c-brief.md) printf partial; return 1 ;; esac
  command cat "$@"
}
F
for b in b c; do
  : > "$A"; rm -f "$H"/codex-out-*.txt
  if [ "$b" = b ]; then sid=same; else sid=new; fi
  SID=$sid LIMITIN=main LIMITHIT="You've hit your usage limit." BASH_ENV="$T/broken" \
    t no "incomplete carry ($sid)" "cannot write" bash "$CX" read "$R" "$b" "$W"
  is "no second launch ($sid)" test "$(grep -c '^exec ' "$A")" = 1
done
# A new conversation needs the first part's events, even if it had no messages.
cat > "$T/drop-events" <<'F'
mv() {
  command mv "$@" || return 1
  case "$2" in *-part1.jsonl) rm -f "$2" ;; esac
}
F
: > "$A"; rm -f "$H"/codex-out-*.txt
SID=lost LIMITIN=main LIMITHIT="You've hit your usage limit." BASH_ENV="$T/drop-events" \
  t no "missing first-part events" "cannot write" bash "$CX" read "$R" h "$W"
is "missing events prevent a second launch" test "$(grep -c '^exec ' "$A")" = 1
rm -f "$H"/codex-out-*.txt "$H/plans.md"

# Fail after returning the header of a multi-line old log. Reading the header
# alone still works, so the failure happens in the replacement pipeline.
cat > "$T/short-read" <<'F'
tr() {
  if [ "$*" = '-d \r' ] && [ "${col:-}" = tokens ]; then
    IFS= read -r first || return 1
    printf '%s\n' "$first"
    if IFS= read -r rest; then return 1; fi
  else command tr "$@"; fi
}
F
log="$H/runs-log.csv"
printf '%s\n' 'date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session' \
  '2026-12-17T00:00Z,old,r,read,xhigh,m,1,0,yes,ok,1%,2%,n/a,n/a,codex,b,l,s' > "$log"
cp "$log" "$T/intact"
BASH_ENV="$T/short-read" x 0 "failed log upgrade reported" "could not write" bash "$CX" read "$R" i "$W"
is "a failed upgrade keeps the original log" cmp "$T/intact" "$log"

# Two tasks with the same leaf and start time are independent.
for branch in a b; do
  folder="$H/runs/$branch/todo"; mkdir -p "$folder"
  printf 'start: %s\nsession: none\n' "$now" > "$folder/piece.txt"
  t ok "finish $branch/todo" bash "$CX" piece done "$folder" claude codex 2 1 0 yes "$branch"
done
is "both nested tasks recorded" test "$(tail -n 2 "$H/pieces.csv" | cut -d, -f2,3)" = $'a/todo,a\nb/todo,b'

# Windows cannot create this Unix filename. Supply the same literal key there.
folder="$H/runs/"'alpha\new'; : > "$T/literal"
if (pwd -W) >/dev/null 2>&1; then
  folder="$H/runs/literal"
  cat > "$T/literal" <<'F'
tr() {
  if [ "${FUNCNAME[1]:-}" = flat ]; then
    IFS= read -r key
    [ "$key" != literal ] || key='alpha\new'
    command tr "$@" <<< "$key"
  else command tr "$@"; fi
}
F
fi
mkdir "$folder"
t ok "start literal task" bash "$CX" piece start "$folder"
BASH_ENV="$T/literal" t ok "finish literal task" bash "$CX" piece done "$folder" claude codex 2 1 0 yes
is "the key contains a literal backslash" test "$(tail -n 1 "$H/pieces.csv" | cut -d, -f2)" = 'alpha\new'
sed '/^end: /d' "$folder/piece.txt" > "$T/open"; mv "$T/open" "$folder/piece.txt"
cp "$H/pieces.csv" "$T/literal-rows"
BASH_ENV="$T/literal" t ok "retry literal task" bash "$CX" piece done "$folder" claude codex 2 1 0 yes
is "literal retry restores end" grep -q '^end: ' "$folder/piece.txt"
is "literal retry preserves row count" cmp "$T/literal-rows" "$H/pieces.csv"
echo "read $W" > "$folder/review-run.txt"
BASH_ENV="$T/literal" t ok "findings of the literal task" bash "$CX" findings "$folder" review 2 1
BASH_ENV="$T/literal" t no "the literal task's findings only once" "already recorded" bash "$CX" findings "$folder" review 2 1

# Hold the first writer between the empty check and the header until its
# competitor finishes (or the wait expires because the competitor is locked out).
cat > "$T/hold" <<'F'
hold_header() {
  if (set -C; : > "$RACE.first") 2>/dev/null; then
    local i=0
    while [ ! -e "$RACE.done" ] && [ "$i" -lt 30 ]; do sleep 0.1; i=$((i+1)); done
  fi
}
set -T
trap 'case "$BASH_COMMAND" in echo*head*" > "*|echo*date,task,*" > "*) hold_header ;; esac' DEBUG
F
writer() (
  export BASH_ENV="$T/hold" RACE="$file"
  case "$kind" in
    runs-log) bash "$CX" read "$R" "$1" "$W" ;;
    review-results) bash "$CX" findings "$R" "$1" 2 1 ;;
    pieces) bash "$CX" piece done "$H/runs/$1" claude codex 2 1 0 yes ;;
  esac
  rc=$?; touch "$file.done"; exit "$rc"
)
for b in d e; do mkdir "$H/runs/$b"; t ok "start $b" bash "$CX" piece start "$H/runs/$b"; done
for kind in runs-log review-results pieces; do
  file="$H/$kind.csv"; rm -f "$file"
  writer d > "$T/left" 2>&1 & pid=$!
  writer e > "$T/right" 2>&1; right=$?; wait "$pid"; left=$?
  col=3; [ "$kind" != pieces ] || col=2
  n=$((n+1))
  [ "$left,$right" = 0,0 ] && [ "$(grep -c '^date,task,' "$file")" = 1 ] &&
    [ "$(cut -d, -f"$col" "$file" | tail -n +2 | sort)" = $'d\ne' ] ||
    { echo "FAIL: concurrent $kind"; cat "$T/left" "$T/right" "$file"; fail=1; }
  if [ "$kind" = runs-log ]; then
    # Repeat with a log from before the tokens column. Both old and new rows must survive.
    cut -d, -f1-18 "$file" > "$T/old"; mv "$T/old" "$file"
    writer f > "$T/left" 2>&1 & pid=$!
    writer g > "$T/right" 2>&1; right=$?; wait "$pid"; left=$?
    n=$((n+1))
    [ "$left,$right" = 0,0 ] && [ "$(cut -d, -f3 "$file" | tail -n +2 | sort)" = $'d\ne\nf\ng' ] &&
      awk -F, 'NF != 23 { exit 1 }' "$file" ||
      { echo "FAIL: concurrent log upgrade"; cat "$T/left" "$T/right" "$file"; fail=1; }
  fi
done

# Restore exactly the state after the row was written but before end was saved.
t ok "start a separate task" bash "$CX" piece start "$R"
t ok "finish the separate task" bash "$CX" piece done "$R" claude codex 2 1 0 yes
sed '/^end: /d' "$R/piece.txt" > "$T/open"; mv "$T/open" "$R/piece.txt"
cp "$H/pieces.csv" "$T/rows"
t ok "retry an interrupted finish" bash "$CX" piece done "$R" claude codex 2 1 0 yes
is "the marker is finished" grep -q '^end: ' "$R/piece.txt"
is "no second row" cmp "$T/rows" "$H/pieces.csv"

printf '#!/bin/sh\nexit 1\n' > "$T/bin/timeout"; chmod +x "$T/bin/timeout"
echo 'BEGIN { *CORE::GLOBAL::fork = sub () { undef } } 1;' > "$T/bin/NoFork.pm"
: > "$A"
PERL5LIB="$T/bin" PERL5OPT=-MNoFork t no "failed fork" "fork" bash "$CX" check
is "failed fork never starts Codex" test ! -s "$A"
;;
accounts-gaps)
BK="$T/backup home"; BS="$BK/sessions/2026/12/18"; mkdir -p "$S" "$BS"
printf "${good}codex_reports: plus\ncodex_backup: %s\n" "$BK" > "$H/plans.md"
hit="You've hit your usage limit."; mark="$H/codex-out-main.txt"; stamp=2026-12-18T10:00:00
rec "$stamp.09Z" "$(win 20 $soon)" > "$F"
rec "$stamp.08Z" "$(win 5 $soon)" > "$BS/rollout-backup.jsonl"
touch "$H/codex-stopped.md"
x 0 "resume with the older 20% record" "on the main account" bash "$CX" resume
is "resume saved the 20% reading" grep -qF "$stamp.09Z " "$H/codex-resumed.txt"
if [ "$2" = unix ]; then
  # E starts before A, but will report its limit after A's newer session disappears.
  LIMITIN=main LIMITHIT="$hit" pause_read e exec; late=$paused
fi
src="$S/rollout-builder.jsonl"; copy="$BS/rollout-builder.jsonl"
{ echo '{"type":"session_meta"}'
  rec "$stamp.1Z" "$(win 63 $soon)" | sed 's/token_count/token\\u005fcount/;s/rate_limits/rate\\u005flimits/'
  tok "$stamp.1Z" 77
} > "$src"
# Pause B in exec so A can finish without racing the sign-in timeout.
if [ "$2" = unix ]; then pause_read b exec; fi
LIMITIN=main LIMITHIT="$hit" x 0 "A continues on backup" "in the same conversation" bash "$CX" read "$R" a "$W"
is "main read the escaped usage" grep -qF "record: $stamp.1Z " "$mark"
is "backup kept its own usage" grep -qF 'week=5%->5%' <<< "$out"
is "the copy kept the token totals" grep -qF '"total_tokens":77' "$copy"
if [ "$2" = unix ]; then
  cp "$mark" "$T/saved"
  touch "$T/b.go"; wait "$paused"; first=$?
  is "B finished on main" test "$first" = 0
  is "B used the unchanged main record" grep -qF 'week=63%->63%' "$T/b.out"
  is "B left A's warning intact" cmp -s "$T/saved" "$mark"
  cp "$T/saved" "$mark"
fi

rm "$src"
x 0 "the older resume cannot override A's warning" "account: backup" bash "$CX" account
rm -f "$H/codex-resumed.txt"
x 0 "only the older 20% remains" "account: backup" bash "$CX" account
if [ "$2" = unix ]; then
  touch "$T/e.go"; wait "$late"; first=$?
  is "E finished on backup" test "$first" = 0
  is "E hit the main limit on the older record" grep -q ',e-part1,read,.*,limit,20%,20%,.*,main,' "$H/runs-log.csv"
  is "E did not replace A's warning" cmp -s "$T/saved" "$mark"
  rec "$stamp.1Z" "$(win 63 $soon)" > "$F"
  x 0 "A's unchanged reading is still blocked after E" "account: backup" bash "$CX" account
  cp "$T/saved" "$mark"
fi
rec "$stamp.09Z" "$(win 95 $((now - 2700)) 300)" "$(win 20 $soon)" > "$F"
x 0 "a passed reset from the older record cannot reopen main" "account: backup" bash "$CX" account
rec "$stamp.100Z" "$(win 21 $soon)" > "$F"
x 0 "different usage at the same instant" "account: backup" bash "$CX" account
rec "$stamp.1001Z" "$(win 22 $soon)" > "$F"
x 0 "a fraction later main has room" "account=main" bash "$CX" read "$R" c "$W"
is "newer usage clears the warning" test ! -e "$mark"

if [ "$2" = unix ]; then
  LIMITIN=main LIMITHIT="$hit" pause_read d exec
  mkdir "$mark"; touch "$T/d.go"; wait "$paused"
  is "a failed warning write is reported" grep -qF "could not save" "$T/d.out"
  rmdir "$mark"
fi

# With no readable timestamp at the limit, the warning itself dates the evidence.
for missing in none unread; do
  rm -f "$F" "$mark"
  if [ "$missing" = unread ]; then echo broken > "$F.zst"; name=g; else name=f; fi
  LIMITIN=main LIMITHIT="$hit" x 0 "limit with $missing" "went on with the backup account" bash "$CX" read "$R" "$name" "$W"
  is "saved $missing" grep -q "^record: $missing" "$mark"
  rm -f "$F.zst"
  for offset in -3600 60; do
    at=$(perl -MPOSIX=strftime -e 'print strftime("%Y-%m-%dT%H:%M:%SZ", gmtime(time + $ARGV[0]))' -- "$offset")
    rec "$at" "$(win 20 $soon)" > "$F"
    if [ "$offset" -lt 0 ]; then x 0 "reading predates $missing warning" "account: backup" bash "$CX" account
    else x 0 "reading after $missing warning" "account: main" bash "$CX" account; fi
  done
done
# A warning from an older version gives only the minute.
printf 'Out since 2026-12-18T10:00Z: limit\ntried: 0\nrecord: none\n' > "$mark"
rec 2026-12-18T10:00:20Z "$(win 20 $soon)" > "$F"
x 0 "reading in the minute of an old warning" "account: backup" bash "$CX" account
rec 2026-12-18T10:01:00Z "$(win 20 $soon)" > "$F"
x 0 "reading after the minute of an old warning" "account: main" bash "$CX" account
;;
regressions)
pause_read a
LIMITHIT="You've hit your usage limit." x 3 "another run stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" b "$W"
touch "$T/a.go"; wait "$paused"; first=$?; n=$((n+1))
[ "$first" = 3 ] && grep -q 'CODEX IS STOPPED' "$T/a.out" && [ "$(grep -c '^exec ' "$A")" = 1 ] ||
  { echo "FAIL: launch after stop, exit $first: $(cat "$T/a.out")"; fail=1; }
rm -f "$H/codex-stopped.md"

: > "$A"; pause_read c
out=$(bash "$CX" read "$R" c "$W" 2>&1); second=$?
touch "$T/c.go"; wait "$paused"; first=$?; n=$((n+1))
{ [ "$first,$second" = 2,0 ] || [ "$first,$second" = 0,2 ]; } &&
  grep -q 'already used' <<< "$out $(cat "$T/c.out")" && [ "$(grep -c '^exec ' "$A")" = 1 ] ||
  { echo "FAIL: simultaneous run name, exits $first,$second, launches $(grep -c '^exec ' "$A")"; fail=1; }

# Fail each half of the comparison in turn, after a fix really changed a file.
t ok "build for the comparison" bash "$CX" build "$R" d "$W"
export REAL_GIT="$(command -v git)"
cat > "$T/bin/git" <<'G'
#!/bin/sh
case "$1 $CX_TEST_DIFF $*" in
  "diff names "*--name-only*) exit 1 ;;
  "diff patch "*--no-textconv*) echo incomplete; exit 1 ;;
esac
exec "$REAL_GIT" "$@"
G
chmod +x "$T/bin/git"
for part in names patch; do
  echo 'Answer each: 1' > "$R/$part-brief.md"
  out=$(CX_TEST_DIFF=$part WRITES=changed ANSWER=$'ANSWERS\n1 | fixed | changed | seen' bash "$CX" fix "$R" "$part" "$W" builder 2>&1); got=$?; n=$((n+1))
  [ "$got" = 0 ] && grep -q 'could not be recorded' <<< "$out" && grep -q '1 of 1 points fixed' <<< "$out" &&
    ! grep -Eq 'changed no file|every file this round|CHANGED, BUT' <<< "$out" ||
    { echo "FAIL: failed Git comparison ($part) -> $got $out"; fail=1; }
  if [ "$part" = names ]; then
    is "a failed file list keeps the valid patch" grep -q '^+builder ' "$R/names-changes.diff"
    is "the patch is still reported" grep -q 'names-changes.diff' <<< "$out"
    is "the failed file list is discarded" test ! -e "$R/names-changes.txt"
  else
    is "a partial patch is discarded" test ! -e "$R/patch-changes.diff"
  fi
done
rm "$T/bin/git"; hash -r

mkdir -p "$S"
for order in first last; do
  { [ "$order" = first ] && rec 2026-12-18T23:10:00Z "$(win 100 $soon)"
    rec 2026-12-18T23:10:00.000Z "$(win 20 $soon)"
    [ "$order" = last ] && rec 2026-12-18T23:10:00Z "$(win 100 $soon)"
  } > "$F"
  lim "equal times with different precision, limit $order" "week: 100% used"
  rm -f "$H/codex-stopped.md"
done
rm "$F"

comma="$H/runs/app,west"; space="$H/runs/app west"
mkdir "$comma" "$space"; B > "$comma/review-1-brief.md"; B > "$space/review-1-brief.md"
CLAUDE_CODE_SESSION_ID= t ok "start the comma task" bash "$CX" piece start "$comma"
tok 2099-01-01T00:00:00Z 321 > "$S/rollout-builder.jsonl"
t ok "read in a task with a comma" bash "$CX" read "$comma" review-1 "$W"
tok 2099-01-01T00:00:00Z 987 > "$S/rollout-builder.jsonl"
CX_EFFORT=high t ok "same review name in a task with a space" bash "$CX" read "$space" review-1 "$W"
t ok "record its findings" bash "$CX" findings "$comma" review-1 2 1
t ok "the other task has its own findings" bash "$CX" findings "$space" review-1 3 2
t no "duplicate findings with a comma" "already recorded" bash "$CX" findings "$comma" review-1 2 1
n=$((n+1)); [ "$(cut -d, -f2- "$H/review-results.csv" | tail -n +2)" = "app%2Cwest,review-1,xhigh,321,2,1
app west,review-1,high,987,3,2" ] ||
  { echo "FAIL: review accounting with a comma: $(cat "$H/review-results.csv")"; fail=1; }
CLAUDE_CODE_SESSION_ID= t ok "finish the comma task" bash "$CX" piece done "$comma" claude codex 2 1 0 yes
is "only the comma task's run and tokens" test "$(tail -1 "$H/pieces.csv" | cut -d, -f2,14,17)" = "app%2Cwest,1,321"

# Numeric-looking task and run names keep their leading zeros. Log all four before looking any up.
for task in 001 1; do
  mkdir "$H/runs/$task"
  printf 'start: %s\nsession: none\n' "$now" > "$H/runs/$task/piece.txt"
  for run in 007 7; do echo "read $W" > "$H/runs/$task/$run-run.txt"; done
done
stamp=$(date -u +%Y-%m-%dT%H:%MZ)
while read -r task run effort tokens; do
  echo "$stamp,$task,$run,read,$effort,m,1,0,yes,ok,0%,0%,n/a,n/a,codex,b,l,s,$tokens,n/a,main,n/a,n/a" >> "$H/runs-log.csv"
done <<'ROWS'
001 007 max 11
001 7 medium 22
1 007 high 44
1 7 xhigh 88
ROWS
for task in 001 1; do
  for run in 007 7; do t ok "findings for $task/$run" bash "$CX" findings "$H/runs/$task" "$run" 2 1; done
  CLAUDE_CODE_SESSION_ID= t ok "finish task $task" bash "$CX" piece done "$H/runs/$task" claude codex 4 2 0 yes
done
t no "repeat 001/007" "already recorded" bash "$CX" findings "$H/runs/001" 007 2 1
is "each review keeps its own effort and tokens" test "$(tail -n 4 "$H/review-results.csv" | cut -d, -f2-)" = "001,007,max,11,2,1
001,7,medium,22,2,1
1,007,high,44,2,1
1,7,xhigh,88,2,1"
is "separate run counts and token totals" test "$(tail -n 2 "$H/pieces.csv" | cut -d, -f2,14,17)" = "001,2,33
1,2,132"
;;
access)
# A run with no Claude model named is refused before Codex starts; every other test names one.
t no "a run with no Claude model named" "CX_CLAUDE is not set" bash "$CX" read "$R" a "$W"; n=$((n+1)); [ ! -e "$A" ] || ! grep -q exec "$A" || { echo "FAIL: Codex was started without CX_CLAUDE"; fail=1; }
export CX_CLAUDE=n/a
has() { n=$((n+1)); tail -1 "$A" | grep -qF -- "$2" || { echo "FAIL: $1 -> $(tail -1 "$A")"; fail=1; }; }
export SID=builder; t ok "check" bash "$CX" check
LOGIN="Logged in using an API key" t no "check with an API key" "another way" bash "$CX" check
LOGIN="Logged in using an API key" t no "run with an API key" "another way" bash "$CX" read "$R" a "$R"
[ "$2" = cmd ] || LOGIN="Not logged in" t no "check when signed out" "is not signed in" bash "$CX" check
printf '#!/bin/sh\nexit 1\n' > "$T/bin/git"; chmod +x "$T/bin/git"; t no "check with a git that does not work" "Git is not installed" bash "$CX" check; rm "$T/bin/git"; hash -r
t ok "build in linked worktree" bash "$CX" build "$R" a "$W"; has "build args" "exec -m gpt-6.3-astra -c model_reasoning_effort=high -c model_provider=openai -s workspace-write --json"; starts a 1
bad_call() {
  local mode=$1 name=$2 usage="usage: cx.sh $1 <run-folder> <name> <work-folder>"
  shift 2
  [ "$mode" != fix ] || usage="$usage <session-id>"
  B > "$R/$name-brief.md"; : > "$A"
  t no "$name" "$usage" bash "$CX" "$mode" "$R" "$name" "$@"
  is "$name: exact usage" grep -qxF "cx: $usage" <<< "$out"
  starts "$name" 0
  is "$name: no sign-in" test ! -s "$A"
  is "$name: only the brief" test "$(find "$R" -name "$name*")" = "$R/$name-brief.md"
}
for mode in read build; do
  bad_call "$mode" "$mode-builder" "$W" builder
  bad_call "$mode" "$mode-empty" "$W" ""
  bad_call "$mode" "$mode-short"
done
bad_call fix fix-extra "$W" builder extra
bad_call fix fix-missing "$W"
is "missing session explained" grep -qF "fix needs the build's session id" <<< "$out"
bad_call fix fix-empty "$W" ""
is "empty session explained" grep -qF "fix needs the build's session id" <<< "$out"
t no "name reused" "already used" bash "$CX" build "$R" a "$W"
echo 1 > "$R/partial-exit.txt"; t no "leftover exit file" "already used" bash "$CX" read "$R" partial "$R"
export SID=judge; t ok "read in worktree" env CODEX_API_KEY=x bash "$CX" read "$R" b "$W"; has "read args" "model_reasoning_effort=xhigh -c model_provider=openai --skip-git-repo-check -s read-only --json"; starts b 1
[ "$(tr -d "\r" < "$R/b.md")" = answer ] || { echo "FAIL: no answer file"; fail=1; }; [ "$2" = cmd ] || { tail -1 "$A" | grep -q 'key=$' || { echo "FAIL: API key passed on"; fail=1; }; }
t ok "read in clean main checkout" bash "$CX" read "$R" c "$T/main"
touch "$T/main/.env.example"; t ok "read with only .env.example" bash "$CX" read "$R" d "$T/main"
mkdir "$T/main/sub"; touch "$T/main/.env.local"; t no "main checkout with .env.local" "env files" bash "$CX" read "$R" e "$T/main"
t no "its subfolder" "env files" bash "$CX" read "$R" e "$T/main/sub"; rm "$T/main/.env.local"
git -C "$T/main" checkout -q -b cx/main; t no "build in main checkout" "not a linked worktree" bash "$CX" build "$R" e "$T/main"
t no "build in worktree outside worktrees" "not under" bash "$CX" build "$R" e "$T/x/self"
t no "build in another task's worktree" "different tasks" bash "$CX" build "$R" e "$W2"
t no "run folder outside runs" "must be under" bash "$CX" read "$T/outside" e "$T/main"
t no "fix resuming the judge" "did not build" bash "$CX" fix "$R" e "$W" judge
t no "fix with unknown session" "did not build" bash "$CX" fix "$R" e "$W" other
printf 'May change: /bad\nMay change:\n' >> "$R/f-brief.md"
export SID=builder; t ok "fix resuming the builder" bash "$CX" fix "$R" f "$W" builder; has "fix args" "-s workspace-write resume builder"; starts f 1
n=$((n+1)); ! grep -E 'allowed files|CHANGED OUTSIDE' <<< "$out" || { echo "FAIL: fix checked the allowed files"; fail=1; }
t no "name with a path" "run name may only" bash "$CX" read "$R" ../x "$R"
t no "name starting with a dash" "run name may only" bash "$CX" read "$R" -x "$R"
t no "bad effort" "unknown effort" env CX_EFFORT=silly bash "$CX" read "$R" g "$R"
t ok "effort and model override" env CX_EFFORT=max CX_MODEL=other-model bash "$CX" read "$R" h "$R"; has "override args" "exec -m other-model -c model_reasoning_effort=max"
t no "read in a folder with no repo" "cannot identify repository" bash "$CX" read "$R" g "$T/plain"
LOGIN="Error checking login status" t no "unclear sign-in" "could not tell" bash "$CX" check
mkdir -p "$HOME/.codex"; echo 'openai_base_url = "https://x"' > "$HOME/.codex/config.toml"; t no "redirected Codex" "another address" bash "$CX" check; rm "$HOME/.codex/config.toml"
echo '# openai_base_url = "x"' > "$HOME/.codex/config.toml"; LOGIN='Logged in using ChatGPT' t ok 'commented-out address' bash "$CX" check; rm "$HOME/.codex/config.toml"
NOANSWER=1 bash "$CX" read "$R" j "$R" >/dev/null 2>&1 && { echo "FAIL: empty answer accepted"; fail=1; }; n=$((n+1))
echo x > "$R/.env"; t no "env file in the run folder" "run folder holds env" bash "$CX" read "$R" g "$R"; rm "$R/.env"
case "$(uname)" in MINGW*|MSYS*) ;; *)  # names Windows can't have
  mkdir "$T/main/a"$'\t'"b"; touch "$T/main/a"$'\t'"b/.env"; t no "env file in an oddly named folder" "env files" bash "$CX" read "$R" g "$T/main"; rm -r "$T/main/a"$'\t'"b" ;; esac
if [ "$(uname)" = Linux ]; then mkdir -p "$HOME/CODEX-HANDOFF/runs/self"; B > "$HOME/CODEX-HANDOFF/runs/self/g-brief.md"
  t no "folder that differs only in upper case" "must be under" bash "$CX" read "$HOME/CODEX-HANDOFF/runs/self" g "$R"; fi
mkdir -p "$W/self"; B > "$R/p-brief.md"; t no "folder inside a worktree, not its root" "not a worktree root" bash "$CX" build "$R" p "$W/self"; rmdir "$W/self"
# Keep the build and first fix above for the round and findings checks.
mkdir -p "$S"
rec 2026-12-18T10:40:00Z "$(win 20.0 $soon)" >> "$F"
# Round limits
t ok "second fix round" bash "$CX" fix "$R" q1 "$W" builder; t ok "third fix round" bash "$CX" fix "$R" q2 "$W" builder
t no "fourth fix round" "3 fix rounds already ran" bash "$CX" fix "$R" q3 "$W" builder
t no "an override that doesn't name the run" "3 fix rounds already ran" env CX_EXTRA_ROUND=1 bash "$CX" fix "$R" q3 "$W" builder
t ok "fourth fix round with the user's OK" env CX_EXTRA_ROUND=q3 bash "$CX" fix "$R" q3 "$W" builder
t no "Best value's single round" "1 fix rounds already ran" env CX_ROUNDS=1 bash "$CX" fix "$R" q8 "$W" builder
t no "more rounds than any mode has" "CX_ROUNDS" env CX_ROUNDS=9 bash "$CX" fix "$R" q8 "$W" builder
echo stopped > "$H/codex-stopped.md"; x 3 "a stop comes before the round limit" "CODEX IS STOPPED" bash "$CX" fix "$R" q8 "$W" builder; rm "$H/codex-stopped.md"
for b in 1 2 3 4; do t ok "review $b" bash "$CX" read "$R" review-$b "$W"; done
n=$((n+1)); grep -q ",review-1,read,xhigh," "$H/runs-log.csv" && grep -q ",review-2,read,high," "$H/runs-log.csv" && grep -q ",review-4,read,high," "$H/runs-log.csv" || { echo "FAIL: review efforts -> $(grep ,review- "$H/runs-log.csv")"; fail=1; }
t ok "the findings of a review" bash "$CX" findings "$R" review-2 5 3; n=$((n+1)); [ "$(head -1 "$H/review-results.csv")" = "date,task,run,effort,tokens,found,confirmed" ] && tail -1 "$H/review-results.csv" | grep -q ",self,review-2,high,n/a,5,3$" || { echo "FAIL: review results -> $(cat "$H/review-results.csv")"; fail=1; }
t no "the same review's findings twice" "already recorded" bash "$CX" findings "$R" review-2 5 3
t no "more confirmed than made" "more findings confirmed" bash "$CX" findings "$R" review-3 2 3
t no "a count that is not a number" "whole numbers" bash "$CX" findings "$R" review-3 two 1
t no "findings for a run that is not a read run" "is not a read run" bash "$CX" findings "$R" a 1 1
t no "findings for a run that never ran" "is not a read run" bash "$CX" findings "$R" nosuch 1 1
t no "fifth review" "4 reviews already ran" bash "$CX" read "$R" review-5 "$W"
t ok "fifth review with the user's OK" env CX_EXTRA_ROUND=review-5 bash "$CX" read "$R" review-5 "$W"
;;
starts)
# A separate task with failed starts and its own builder.
mkdir -p "$S"
rec 2026-12-18T10:40:00Z "$(win 20.0 $soon)" >> "$F"
R2="$H/runs/self-b"; mkdir -p "$R2"; for b in b0 f1 f2 f3 f4 f5; do B > "$R2/$b-brief.md"; done
SID=builder2 bash "$CX" build "$R2" b0 "$W2" >/dev/null 2>&1; for b in e1 e2 e3; do echo "fix $W2" > "$R2/$b-run.txt"; : > "$R2/$b.jsonl"; done; echo '{"type":"error","message":"could not start"}' > "$R2/e1.jsonl"; echo '{"type":"turn.failed","error":{"message":"could not start"}}' > "$R2/e2.jsonl"
for b in f1 f2 f3; do SID=builder2 t ok "fix round $b after starts that never reached Codex" bash "$CX" fix "$R2" $b "$W2" builder2; done
SID=builder2 t no "fourth real fix round" "3 fix rounds already ran" bash "$CX" fix "$R2" f4 "$W2" builder2
echo '{"type":"item.completed","item":{"type":"mcp_tool_call","result":{"thread_id":"judge"}}}' >> "$R2/b0.jsonl"
SID=judge t no "a session id that only appears in a build's output" "did not build in this worktree" env CX_EXTRA_ROUND=f5 bash "$CX" fix "$R2" f5 "$W2" judge
;;
paths)
# CODEX_HANDOFF_HOME and CODEX_HANDOFF_WORKTREES move the folders
AH="$T/alt home"; mkdir -p "$AH/runs/self"; B > "$AH/runs/self/k-brief.md"; B > "$AH/runs/self/l-brief.md"
CODEX_HANDOFF_HOME=relative t no "relative CODEX_HANDOFF_HOME" "full paths" bash "$CX" check
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t ok "check with moved folders" bash "$CX" check
out=$(CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" bash "$CX" check 2>&1); n=$((n+1)); grep -qF "alt home" <<< "$out" || { echo "FAIL: check names the moved folder -> $out"; fail=1; }
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t ok "build in a moved worktrees folder" bash "$CX" build "$AH/runs/self" k "$T/x/self"
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t no "build in the default worktrees folder once moved" "not under" bash "$CX" build "$AH/runs/self" l "$W"
case "$(uname)" in MINGW*|MSYS*)  # a Windows path, as setx would store it
  CODEX_HANDOFF_HOME="$(cygpath -w "$AH")" CODEX_HANDOFF_WORKTREES="$(cygpath -w "$T/x")" t ok "Windows-style paths" bash "$CX" read "$AH/runs/self" l "$T/x/self"
  # A home folder that is a junction to another drive or folder, as some users set up
  JT="$T/junction-target"; J="$T/junction"; mkdir -p "$JT/runs/jself" "$JT/worktrees"; B > "$JT/runs/jself/m-brief.md"; B > "$JT/runs/jself/m2-brief.md"
  cmd //c mklink //J "$(cygpath -w "$J")" "$(cygpath -w "$JT")" >/dev/null
  git -C "$T/main" worktree add -q "$J/worktrees/jself" -b cx/jself
  CODEX_HANDOFF_HOME="$J" t ok "build through a junctioned home" bash "$CX" build "$J/runs/jself" m "$J/worktrees/jself"
  CODEX_HANDOFF_HOME="$J" t ok "read through a junctioned home" bash "$CX" read "$J/runs/jself" m2 "$J/worktrees/jself"
  n=$((n+1)); tail -1 "$A" | grep -q "junction-target/runs/jself/m2.md" || { echo "FAIL: answer file not given by its real path -> $(tail -1 "$A")"; fail=1; }
  git -C "$T/main" worktree remove --force "$J/worktrees/jself"; cmd //c rmdir "$(cygpath -w "$J")"
  # The same with the junction pointing to another drive (on GitHub's runners, temp is on C: and RUNNER_TEMP on D:)
  if [ -n "${RUNNER_TEMP:-}" ] && [ "$(cygpath -m "$RUNNER_TEMP" | cut -c1)" != "$(cygpath -m "$T" | cut -c1)" ]; then
    JT="$(cygpath -u "$RUNNER_TEMP")/cx-junction-target"; rm -rf "$JT"; mkdir -p "$JT/runs/xself" "$JT/worktrees"; B > "$JT/runs/xself/n-brief.md"; B > "$JT/runs/xself/o-brief.md"
    cmd //c mklink //J "$(cygpath -w "$J")" "$(cygpath -w "$JT")" >/dev/null
    git -C "$T/main" worktree add -q "$J/worktrees/xself" -b cx/xself
    CODEX_HANDOFF_HOME="$J" t ok "build through a junction to another drive" bash "$CX" build "$J/runs/xself" n "$J/worktrees/xself"
    CODEX_HANDOFF_HOME="$J" t ok "read through a junction to another drive" bash "$CX" read "$J/runs/xself" o "$J/worktrees/xself"
    git -C "$T/main" worktree remove --force "$J/worktrees/xself"; cmd //c rmdir "$(cygpath -w "$J")"; rm -rf "$JT"
  else echo "note: no second drive, skipped the junction-to-another-drive test"; fi ;; esac
CODEX_HANDOFF_HOME="$AH" t no "run folder in the default home once moved" "must be under" bash "$CX" read "$R" j "$R"
;;
forecast)
mkdir -p "$S"
today() { perl -MPOSIX=strftime -e 'print strftime($ARGV[1], gmtime($ARGV[0]))' "$1" "${2:-%Y-%m-%d %H:%M}"; }
record() { rec "$(today "$1" '%Y-%m-%dT%H:%M:%SZ')" "$(win "$2" "$3")" > "$F"; }
has_line() { is "$1" grep -qF -- "$2" <<< "$out"; }
absent() { n=$((n+1)); if grep -qF -- "$2" <<< "$out"; then echo "FAIL: $1 -> $out"; fail=1; fi; }
promise="$H/reset-announced.txt"; claude="$H/claude-week.txt"; url='https://example.org/post?a=1&b=2'
due=$(today $((now+3600))); week=$(today "$soon")
record "$now" 44 "$soon"; lim "no saved readings" "step 2: far ahead of pace"
for bad in "$(today $((now-day)))" "$(today $((now+8*day)))" "${due:0:4}-02-30 12:00" "$due UTC"; do
  t no "invalid promise $bad" "real UTC" bash "$CX" announced "$bad" "$url"
done
for bad in http://example.org 'https://bad link' $'https://bad\tlink' $'https://bad\nlink' 'https://'; do
  t no "invalid link" "https link" bash "$CX" announced "$due" "$bad"
done
is "nothing saved" test ! -e "$promise"
t ok "save a promise" bash "$CX" announced "$due" "$url"
t no "bad replacement" "https link" bash "$CX" announced "$due" http://bad
x 0 "show the promise" "$url" bash "$CX" announced; has_line "shows time saved" "saved "
lim "promise lifts step 2" "step 0: ahead of pace"; has_line "promise time" "$due UTC"; has_line "source" "$url"; has_line "not observed" "not yet been seen"
record "$now" 84 "$soon"; lim "through 84" "step 0:"
record "$now" 85 "$soon"; lim "no lift at 85" "step 3:"
rec "$(today "$now" '%Y-%m-%dT%H:%M:%SZ')" "$(win 85 $((now+3600)) 300)" "$(win 44 "$soon")" > "$F"
lim "no lift for a short window at 85" "step 3:"
record "$now" 100 "$soon"; lim "no lift at the limit" "CODEX IS STOPPED"; rm -f "$H/codex-stopped.md"
record "$now" 44 "$soon"
t ok "save a later promise" bash "$CX" announced "$(today $((now+3*day)))" "$url"
lim "not yet in the 48 hours" "step 2:"
printf '%s\t%s\t%s\n' "$due" "$url" "$((now-2*day))" > "$promise"
lim "new week since the promise" "already happened"; has_line "no second lift" "step 2:"
printf '%s\t%s\t%s\n' "$(today $((now-13*3600)))" "$url" "$((now-15*3600))" > "$promise"
lim "twelve hours passed" "was not seen. The normal reset counts"; has_line "back to normal" "step 2:"
is "reading preserves the promise" test -s "$promise"
printf '%s\t%s\t%s\n' "$(today $((now-3600)))" "$url" "$((now-7200))" > "$promise"
lim "still within twelve hours" "step 0:"
mkdir -p "$T/backup/sessions"; echo "codex_backup: $T/backup" > "$H/plans.md"
rec "$(today "$now" '%Y-%m-%dT%H:%M:%SZ')" "$(win 2 $((now+7*day-900)))" > "$T/backup/sessions/rollout-other.jsonl"
lim "checking the backup keeps the main promise" "provider promised"
t ok "Claude short beside a free account" bash "$CX" claude-week 90 "$week"; record "$now" 84 "$soon"; bash "$CX" announced none > /dev/null
lim "the free account comes before a short Claude" "has room and takes over"; bash "$CX" claude-week none > /dev/null
t ok "the promise again" bash "$CX" announced "$due" "$url"; rm "$H/plans.md"
t ok "clear the promise" bash "$CX" announced none; is "promise gone" test ! -e "$promise"

for bad in -1 101 8x; do t no "bad percentage" "0-100" bash "$CX" claude-week "$bad" "$week"; done
t no "Claude time too far" "8 days" bash "$CX" claude-week 30 "$(today $((now+9*day)))"
t no "Claude reset in the past" "8 days" bash "$CX" claude-week 30 "$(today $((now-day)))"
t ok "Claude is on pace" bash "$CX" claude-week 23 "$week"
x 0 "show Claude" "23% used" bash "$CX" claude-week
lim "not short" "step 2: far ahead of pace"; has_line "Claude clock and age" "23% used, 14% of the time gone, resets $week UTC, reading 0h"
t ok "Claude exactly ten ahead" bash "$CX" claude-week 24 "$week"
lim "both plans ahead" "step 2: Claude's week is short too (24% used)"; has_line "keep urgent work" "Codex keeps work needed now"
echo 'tighter: claude' > "$H/plans.md"; record "$now" 26 "$soon"
CX_LEAD=Planner lim "step 1 despite tighter" "step 1: Claude's week is short too"; has_line "don't shift planning" "Don't move building or planning"
t ok "Claude at 85 late in its week" bash "$CX" claude-week 85 "$due"
lim "short by amount" "short too (85% used)"
printf '%s\t85\t%s\n' "$due" "$((now-day-60))" > "$claude"
lim "old reading" "too old to use"; has_line "usual tighter advice" "Claude is the tighter plan"
printf '%s\t85\t%s\n' "$(today $((now-3600)))" "$((now-7200))" > "$claude"
lim "past Claude reset" "too old to use"; absent "expired reading ignored" "short too"
t ok "remove Claude reading" bash "$CX" claude-week none; is "Claude reading gone" test ! -e "$claude"
rm "$H/plans.md"

# Runs are logged to the minute. Give the newest reading the same precision.
base=$((now / 60 * 60)); log="$H/runs-log.csv"
sample() { printf '%s,task,a,read,high,m,1,0,yes,ok,n/a,%s%%,n/a,n/a,t,b,l,id,0,c,%s\n' "$(today "$1" '%Y-%m-%dT%H:%MZ')" "$2" "$3"; }
record "$base" 44 "$soon"
{ echo 'old,short,line'; sample $((base-4*3600)) 1 n/a; sample $((base-6*3600)) 3 backup
  sample $((base-26*3600)) 2 main; sample $((base-2*3600)) 40 main; } > "$log"
lim "under three hours" "step 2:"; absent "no speed yet" "Estimate"
sample $((base-4*3600)) 36 main >> "$log"
lim "only this account" "Estimate from past use: 2.00 points per hour"
has_line "projected 70" "70% at $(today $((base+13*3600))) UTC (before the normal reset)"
has_line "projected 85" "85% at $(today $((base+20*3600+1800))) UTC"
echo 'codex_run_to: 60' > "$H/plans.md"; lim "chosen line" "60% at "; absent "no default" "70% at "
record "$base" 61 "$soon"; lim "skip passed line" "85% at "; absent "no past level" "60% at "
rm "$H/plans.md"
record "$base" 44 $((base+3600)); lim "too late" "at or after the normal reset"
sample $((base-3600)) 75 main >> "$log"; lim "a line of an older week" "2.00 points per hour"
sample $((base-3000)) 30 main >> "$log"; lim "a late lower line" "2.00 points per hour"
young=$((base+7*day-4*3600)); record "$base" 2 "$young"
sample $((base-5*3600)) 90 main > "$log"
lim "under three points" "week: 2%"; absent "no speed for two points" "Estimate"
record "$base" 12 "$young"; lim "zero at the start of a young week" "3.00 points per hour"
record "$base" 12 $((young+2*3600)); lim "young and too short" "week: 12%"; absent "no speed for two hours" "Estimate"

state="$H/week-main.txt"; history="$H/resets.csv"
rm -f "$state" "$history" "$log"
record $((base-2*day)) 63 $((base+2*day)); t ok "run remembers the week" bash "$CX" read "$R" a "$W"
is "run saved the window" test -s "$state"
record $((base-600)) 22 "$soon"
bash "$CX" limits > "$T/one" & one=$!
bash "$CX" limits > "$T/two" & two=$!
wait "$one"; is "first reader" test "$?" = 0; wait "$two"; is "second reader" test "$?" = 0
is "reset header" grep -qx 'seen,account,used_before,was_due,now_due,plan,kind' "$history"
is "one line for two readers" test "$(grep -c ',early$' "$history")" = 1
is "reset details" grep -q ",main,63,$((base+2*day)),$soon,plus,early" "$history"
lim "last reset" "last 30 days: 1, last "; has_line "no guess" "A chance, not a date: plan on the normal reset."
record $((base-1800)) 5 $((base+7*day-3600)); lim "older record arrives late" "last 30 days: 1,"
is "kept the newer window" grep -q " $soon 22 plus" "$state"
record $((base-300)) 64 $((base+2*day)); lim "the old week written once more" "last 30 days: 1,"
record $((base-200)) 21 "$soon"; lim "the new week again" "last 30 days: 1,"
is "still one line" test "$(grep -c ',early$' "$history")" = 1
record "$base" 4 $((base+7*day-3600)); sed 's/"plus"/"pro"/' "$F" > "$T/pro"; cp "$T/pro" "$F"
lim "plan change not counted" "last 30 days: 1,"; is "plan change recorded" grep -q ',pro,plan-changed$' "$history"
awk -F, 'BEGIN { OFS="," } NR == 2 { $1-=31*86400; $4-=31*86400; $5-=31*86400 } { print }' "$history" > "$T/old"; cp "$T/old" "$history"
lim "only recent resets" "week: 4%"; absent "old and plan changes silent" "Early resets"

# A long tool output can push the newest record far from the end of its file.
far="$S/rollout-far.jsonl"; rm -f "$state" "$history"
record "$((base-900))" 41 "$soon"; touch -d "@$((base-900))" "$F" 2>/dev/null || touch -t "$(date -r $((base-900)) +%Y%m%d%H%M.%S)" "$F"
{ rec "$(today $((base-1200)) '%Y-%m-%dT%H:%M:%SZ')" "$(win 40 "$soon")"; rec "$(today $((base-60)) '%Y-%m-%dT%H:%M:%SZ')" "$(win 45 "$soon")"
  perl -e 'print qq({"timestamp":"x","type":"response_item","payload":{"type":"output","text":"token_count ), "y" x 3000000, qq("}}\n) for 1 .. 3'; } > "$far"
lim "a record 9 MB from the end" "week: 45%"
{ perl -e 'print qq({"type":"x","text":"), "y" x 2000000, qq("}\n)'; rec "$(today $((base-30)) '%Y-%m-%dT%H:%M:%SZ')" "$(win 46 "$soon")"; } >> "$far"
lim "a record at the end" "week: 46%"
# An older record written after a newer one does not win, however far apart they are.
{ perl -e 'print qq({"type":"x","text":"), "y" x 2000000, qq("}\n)'; rec "$(today $((base-600)) '%Y-%m-%dT%H:%M:%SZ')" "$(win 41 "$soon")"; } >> "$far"
lim "an older record at the end" "week: 46%"
# Windows can show a file as unchanged for hours while Codex still adds to it.
rec "$(today $((base-10)) '%Y-%m-%dT%H:%M:%SZ')" "$(win 47 "$soon")" >> "$far"
touch -d "@$((base-80000))" "$far" 2>/dev/null || touch -t "$(date -r $((base-80000)) +%Y%m%d%H%M.%S)" "$far"
lim "a file whose changed time is late" "week: 47%"
rm "$far"
record "$base" 44 "$soon"
for file in "$promise" "$claude" "$state" "$history" "$log"; do echo broken > "$file"; done
lim "damage leaves the step alone" "step 2: far ahead of pace"
has_line "one promise warning" "Cannot read reset-announced.txt"; has_line "Claude warning" "Cannot read claude-week.txt"
absent "bad log silent" "Estimate"; absent "bad history silent" "Early resets"
rm "$state" "$log"; mkdir "$state" "$log"
x 0 "run goes on without a writable state file" "step 2: far ahead of pace" bash "$CX" read "$R" b "$W"
has_line "run warns about the announcement" "Cannot read reset-announced.txt"
has_line "run warns about Claude" "Cannot read claude-week.txt"
is "log directory left alone" test -d "$log"
;;
pace)
# Usage limits: the reading, the steps, the saved stop, the run log, the round limits and the plans
lim "limits with no record" "step unknown"
mkdir -p "$S"; rec 2026-12-18T01:00:00Z "$(win 10.0 $soon)" > "$F"; lim "on pace" "step 0"; lim "names the week" "week: 10% used, 14% of the time gone"
ago() { perl -MPOSIX -e 'print strftime("%Y-%m-%dT%H:%M:%SZ", gmtime(time - $ARGV[0]))' "$1"; }
rec "$(ago 14700)" "$(win 10.0 $soon)" > "$S/rollout-age.jsonl"; lim "a record of four hours ago says its age" "This record is 4 hours old"
rec "$(ago 60)" "$(win 10.0 $soon)" > "$S/rollout-age.jsonl"; n=$((n+1)); out=$(bash "$CX" limits 2>&1); grep -q "step 0" <<< "$out" && ! grep -q "hours old" <<< "$out" || { echo "FAIL: a fresh record has no age warning -> $out"; fail=1; }; rm "$S/rollout-age.jsonl"
rec 2026-12-18T01:30:00Z "$(win 24.0 $soon)" >> "$F"; lim "ahead of pace" "step 1: ahead of pace"
lim "step 1 without Planner" "Codex stops building work that is not in Max quality"; CX_LEAD=Planner lim "step 1 in Planner" "Codex stops planning work that is not in Max quality"
rec 2026-12-18T02:00:00Z "$(win 31.5 $soon)" >> "$F"; lim "rounds up" "week: 32% used"
rec 2026-12-18T03:00:00Z "$(win 99.0 $soon)" null false premium > "$S/rollout-b.jsonl"; lim "another limit's record is ignored" "week: 32% used"
echo '{"timestamp":"2026-12-18T03:30:00Z","type":"response_item","payload":{"text":"\"rate_limits\":{\"primary\":{\"used_percent\":99.0}}"}}' >> "$F"; lim "a conversation line is ignored" "week: 32% used"
mkdir -p "$S/../../../2020/01/01"; O="$S/../../../2020/01/01/rollout-old.jsonl"; rec 2026-12-18T03:40:00Z "$(win 33.0 $soon)" > "$O"; lim "a resumed older session counts" "week: 33% used"
touch -t 202001010000 "$O"; lim "a file untouched for months does not" "week: 32% used"; rm "$O"
t ok "build with a usage record" bash "$CX" build "$R" q0 "$W"; n=$((n+1)); tail -1 "$H/runs-log.csv" | grep -qF ",q0,build,high,gpt-6.3-astra,0,0,yes,ok,32%,32%,n/a,n/a,,,,builder" || { echo "FAIL: run log -> $(cat "$H/runs-log.csv")"; fail=1; }
# Tokens per run: the session's running total at the end of the run less the total before it began.
K="$S/rollout-2026-12-18T00-00-00-tokrun.jsonl"; { tok 2020-01-01T00:00:00Z 1000; tok 2020-01-01T00:01:00Z 4000; tok 2099-01-01T00:00:00Z 4500; tok 2099-01-01T00:01:00Z 9000; } > "$K"
B > "$R/q10-brief.md"; B > "$R/q11-brief.md"; SID=tokrun t ok "a run whose session has token counts" bash "$CX" read "$R" q10 "$W"; n=$((n+1)); tail -1 "$H/runs-log.csv" | grep -q ",tokrun,5000,n/a,main,1[.0-9]*,[^,]*$" || { echo "FAIL: tokens in the log -> $(tail -1 "$H/runs-log.csv")"; fail=1; }
n=$((n+1)); head -1 "$H/runs-log.csv" | grep -q ",session,tokens,claude,account,version,answers$" && sed -n 2p "$H/runs-log.csv" | grep -q ",n/a,n/a,main,1[.0-9]*,[^,]*$" || { echo "FAIL: a run without token counts says n/a -> $(head -2 "$H/runs-log.csv")"; fail=1; }
rm "$K"
# A log written before the tokens column is kept and gets the column.
printf 'date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session\r\n2026-12-17T00:00Z,old,r,read,xhigh,m,1,0,yes,ok,1%%,2%%,n/a,n/a,codex,b,l,s\r\n' > "$H/runs-log.csv"
t ok "a log from before the tokens column" bash "$CX" read "$R" q11 "$W"; n=$((n+1)); [ "$(wc -l < "$H/runs-log.csv" | tr -d ' ')" = 3 ] && sed -n 2p "$H/runs-log.csv" | grep -q "^2026-12-17T00:00Z,old,.*,l,s,n/a,n/a,n/a,n/a,n/a$" && ! ls "$H"/runs-log-before-*.csv >/dev/null 2>&1 || { echo "FAIL: old log not upgraded -> $(cat "$H/runs-log.csv")"; fail=1; }
# A log written before the claude column gets it too, and CX_CLAUDE names the session's Claude model in the new line.
printf 'date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session,tokens\n2026-12-18T00:00Z,old,r,read,xhigh,m,1,0,yes,ok,1%%,2%%,n/a,n/a,codex,b,l,s,77\n' > "$H/runs-log.csv"
B > "$R/q12-brief.md"; CX_CLAUDE="Fable 5.2, test" t ok "a log from before the claude column" bash "$CX" read "$R" q12 "$W"; n=$((n+1)); [ "$(wc -l < "$H/runs-log.csv" | tr -d ' ')" = 3 ] && head -1 "$H/runs-log.csv" | grep -q ",session,tokens,claude,account,version,answers$" && sed -n 2p "$H/runs-log.csv" | grep -q ",l,s,77,n/a,n/a,n/a,n/a$" && tail -1 "$H/runs-log.csv" | grep -q ",n/a,Fable 5.2  test,main,1[.0-9]*,[^,]*$" && ! ls "$H"/runs-log-before-*.csv >/dev/null 2>&1 || { echo "FAIL: claude column -> $(cat "$H/runs-log.csv")"; fail=1; }
echo "old,header" > "$H/runs-log.csv"; t ok "a log with another header is set aside" bash "$CX" read "$R" q9 "$W"; n=$((n+1)); ls "$H"/runs-log-before-*.csv >/dev/null 2>&1 && head -1 "$H/runs-log.csv" | grep -q '^date,task' || { echo "FAIL: log header"; fail=1; }
# A session on an older version set the log aside: its file is put back in order of date, with n/a in the newer columns.
# The file with an unrelated header stays.
printf 'date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session,tokens\r\n2026-12-01T00:00Z,aside,r,read,xhigh,m,1,0,yes,ok,1%%,2%%,n/a,n/a,codex,b,l,s,55\r\n' > "$H/runs-log-before-20261201T000000.csv"
was=$(wc -l < "$H/runs-log.csv" | tr -d ' ')
B > "$R/q13-brief.md"; t ok "a log an older version set aside" bash "$CX" read "$R" q13 "$W"; n=$((n+1)); [ "$(wc -l < "$H/runs-log.csv" | tr -d ' ')" = $((was + 2)) ] && [ ! -e "$H/runs-log-before-20261201T000000.csv" ] && sed -n 2p "$H/runs-log.csv" | grep -q "^2026-12-01T00:00Z,aside,.*,l,s,55,n/a,n/a,n/a,n/a$" && tail -1 "$H/runs-log.csv" | grep -q ",q13," && [ "$(ls "$H"/runs-log-before-*.csv | wc -l | tr -d ' ')" = 1 ] && head -1 "$(ls "$H"/runs-log-before-*.csv)" | grep -q '^old,header$' || { echo "FAIL: set-aside log not put back -> $(ls "$H"; cat "$H/runs-log.csv")"; fail=1; }
# A log that a newer version gave another column is kept as it is, and this run's line has n/a in that column.
{ echo "$(head -1 "$H/runs-log.csv"),later"; echo "2026-12-02T00:00Z,new,r,read,xhigh,m,1,0,yes,ok,1%,2%,n/a,n/a,codex,b,l,s,66,c,main,1.0.0,1/1,x"; } > "$H/runs-log.new"; mv "$H/runs-log.new" "$H/runs-log.csv"
B > "$R/q14-brief.md"; CX_CLAUDE="Fable 5.2" t ok "a log from a newer version" bash "$CX" read "$R" q14 "$W"; n=$((n+1)); [ "$(wc -l < "$H/runs-log.csv" | tr -d ' ')" = 3 ] && head -1 "$H/runs-log.csv" | grep -q ",tokens,claude,account,version,answers,later$" && sed -n 2p "$H/runs-log.csv" | grep -q ",66,c,main,1.0.0,1/1,x$" && tail -1 "$H/runs-log.csv" | grep -q ",q14,.*,Fable 5.2,main,1[.0-9]*,n/a,n/a$" && [ "$(ls "$H"/runs-log-before-*.csv | wc -l | tr -d ' ')" = 1 ] || { echo "FAIL: newer log -> $(ls "$H"; cat "$H/runs-log.csv")"; fail=1; }
rm "$H/runs-log.csv"
echo 'tighter: claude' > "$H/plans.md"; lim "Claude is the tighter plan" "Ask the user before moving work to Claude"; rm "$H/plans.md"
printf 'codex_run_to: 70\r\n' > "$H/plans.md"; lim "ahead of pace is allowed up to the user's line" "step 0: ahead of pace, which plans.md allows until 70% is used"
printf 'codex_run_to: 32\n' > "$H/plans.md"; lim "at the user's line the pace rule is back" "step 1: ahead of pace"
for v in 85 0 070 7x ''; do printf "codex_run_to: $v\n" > "$H/plans.md"; lim "codex_run_to '$v' doesn't count" "step 1: ahead of pace"; done
printf 'codex_run_to: 70\nCodex_Run_To: 40\n' > "$H/plans.md"; lim "two codex_run_to lines don't count" "step 1: ahead of pace"; rm "$H/plans.md"
rec 2026-12-18T04:00:00Z "$(win 44.0 $soon)" >> "$F"; lim "far ahead of pace" "step 2"; echo 'codex_run_to: 70' > "$H/plans.md"; lim "far ahead of pace, allowed" "step 0: ahead of pace"; rm "$H/plans.md"; lim "step 2 keeps tasks the user put in Max quality" "creative work, and tasks the user put in Max quality"
rec 2026-12-18T05:00:00Z "$(win 90.0 $soon)" null true >> "$F"; lim "nearly used up" "step 3"; echo 'codex_run_to: 70' > "$H/plans.md"; lim "codex_run_to never lifts step 3" "step 3"; rm "$H/plans.md"; lim "step 3 lets only work outside Max quality go on" "Work that is not in Max quality goes on without Codex"; lim "extra credits" "Extra credits are on"
t no "a run at 85% used waits for the user" "CX_LOW_OK=self" bash "$CX" read "$R" s1 "$W"; t no "an OK for another task" "CX_LOW_OK=self" env CX_LOW_OK=other bash "$CX" read "$R" s1 "$W"
t ok "a run at 85% used with the user's OK for the task" env CX_LOW_OK=self CX_BUDGET="max quality" CX_LEAD=supervisor bash "$CX" read "$R" s1 "$W"
n=$((n+1)); tail -1 "$H/runs-log.csv" | grep -q ",s1,read,.*,max quality,supervisor," || { echo "FAIL: the task's own modes in the log -> $(tail -1 "$H/runs-log.csv")"; fail=1; }
rec 2026-12-18T06:00:00Z "$(win 90.0 $((now - 60)))" >> "$F"; lim "reset time passed" "Don't assume the window has reset"; lim "reset time passed, step" "step unknown"
rec 2026-12-18T06:10:00Z null >> "$F"; lim "no window in the record" "step unknown"
rec 2026-12-18T06:20:00Z "$(win 10.0 $((now - 60)) 300)" "$(win 20.0 $soon)" >> "$F"; lim "one window expired, one known" "5 hours: unknown"; lim "one window expired, step" "step unknown"
;;
stops)
mkdir -p "$S"
# A reached limit is saved and blocks every run until the user's OK
rec 2026-12-18T07:00:00Z "$(win 100.0 $soon)" >> "$F"; lim "100% without a marker" "CODEX IS STOPPED"
x 3 "read while stopped" "CODEX IS STOPPED" bash "$CX" read "$R" q4 "$W"; x 3 "fix while stopped" "CODEX IS STOPPED" bash "$CX" fix "$R" q4 "$W" builder
rec 2026-12-18T07:10:00Z "$(win 10.0 $soon)" >> "$F"; x 3 "still stopped when the record looks fine again" "CODEX IS STOPPED" bash "$CX" read "$R" q4 "$W"
sed -i.bak '$d' "$F"; x 0 "resume" "may run again" bash "$CX" resume; t ok "read after the user's OK, same record" bash "$CX" read "$R" q4 "$W"
rec 2026-12-18T07:30:00Z "$(win 20.0 $((now - 60)) 300)" "$(win 50.0 $soon)" false codex '"workspace_owner_credits_depleted"' >> "$F"
x 3 "a new record with the marker stops it again" "CODEX IS STOPPED" bash "$CX" read "$R" q5 "$W"; x 0 "resume again" "may run again" bash "$CX" resume
rec 2026-12-18T07:40:00Z "$(win 20.0 $soon)" >> "$F"
if [ "$2" = unix ]; then
  BURN="$F" BURNLINE="$(rec 2026-12-18T07:50:00Z "$(win 100.0 $soon)")" x 0 "a run that uses the last of the allowance finishes, then stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" q5 "$W"
  x 3 "and the next run is refused" "CODEX IS STOPPED" bash "$CX" read "$R" q6 "$W"; bash "$CX" resume >/dev/null; rec 2026-12-18T07:55:00Z "$(win 20.0 $soon)" >> "$F"
  NOISE=1 x 1 "a failure that only mentions limits is not a reached limit" "finished=no" bash "$CX" read "$R" q6 "$W"; n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] || { echo "FAIL: stopped by noise"; fail=1; }
fi
LIMITHIT="You hit your spend cap set in your workspace." x 3 "a spend cap stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" q7 "$W"
n=$((n+1)); tail -1 "$H/runs-log.csv" | grep -q ",q7,read,xhigh,gpt-6.3-astra,0,1,no,limit," || { echo "FAIL: limit in the log -> $(tail -1 "$H/runs-log.csv")"; fail=1; }
x 3 "the run after a reached limit is refused" "Never assume a reset" bash "$CX" build "$R" q8 "$W"; x 0 "resume a third time" "may run again" bash "$CX" resume; x 0 "resume when not stopped" "was not stopped" bash "$CX" resume
LIMITHIT="Disk quota exceeded" x 1 "another error that mentions a quota is not a reached limit" "finished=no" bash "$CX" read "$R" s2 "$W"; n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] || { echo "FAIL: stopped by a disk quota"; fail=1; }
LIMITHIT="Image service out of credits" x 1 "another service's credits are not a reached limit" "finished=no" bash "$CX" read "$R" s4 "$W"; n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] || { echo "FAIL: stopped by another service"; fail=1; }
LIMITHIT="Image service has reached its spend limit." x 1 "another service's spend limit is not a reached limit" "finished=no" bash "$CX" read "$R" s7 "$W"; n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] || { echo "FAIL: stopped by another service's spend limit"; fail=1; }
# Leave a directory where saving the stop must remove the previous resume marker, even on Windows.
rm -f "$H/codex-resumed.txt"; mkdir "$H/codex-resumed.txt"
LIMITHIT="You've reached your spend limit. Contact your administrator for more access." x 3 "the gateway's spend limit stops Codex even if saving the stop fails" "the stop could not be saved" bash "$CX" read "$R" s5 "$W"
rmdir "$H/codex-resumed.txt"; bash "$CX" resume >/dev/null
echo keep > "$H/.cx-write-test"; t ok "a run leaves other files in the folder alone" bash "$CX" read "$R" s6 "$W"; n=$((n+1)); [ "$(cat "$H/.cx-write-test")" = keep ] && [ -z "$(ls "$H"/.cx-write.* 2>/dev/null)" ] || { echo "FAIL: write check left or lost a file"; fail=1; }
rm "$F"; rec 2026-12-18T08:05:00Z "$(win 20.0 $((now - 60)))" null false codex '"workspace_owner_credits_depleted"' | sed 's/"limit_id":"codex"/"limit_id":null/' > "$F"; lim "a record whose limit has no name" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
rec 2026-12-18T08:06:00Z "$(win 20.0 $soon)" > "$F"
# What Codex says outright stops it, with or without a live window; a long tool output after the record doesn't hide it
rec 2026-12-18T08:07:00Z "$(win 20.0 $((now - 60)))" null false codex '"workspace_owner_credits_depleted"' >> "$F"; lim "a marker with no live window" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
rec 2026-12-18T08:10:00Z "$(win 10.0 $soon)" | sed 's/"plan_type"/"spend_control_reached":true,"plan_type"/' >> "$F"; lim "a reached spend cap at 10% used" "CODEX IS STOPPED"
x 0 "resume after the spend cap" "may run again" bash "$CX" resume; lim "limits after the user's OK, same record" "the user let Codex run again"
t ok "a run after the user's OK, same record" bash "$CX" read "$R" s3 "$W"
rec 2026-12-18T08:20:00Z "$(win 100.0 $soon)" >> "$F"; { printf '{"timestamp":"2026-12-18T08:21:00Z","type":"response_item","payload":{"text":"'; head -c 401000 /dev/zero | tr '\0' x; echo '"}}'; } >> "$F"
lim "a record pushed out of the file's tail still counts" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null; rec 2026-12-18T08:30:00Z "$(win 20.0 $soon)" >> "$F"
LIMITHIT="Error running remote compact task: Your workspace is out of credits. Add credits to continue." x 3 "a limit reached while Codex compacts stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" s8 "$W"; bash "$CX" resume >/dev/null
# How Codex classed the failed turn in its own session file counts, whatever the message says; an old record doesn't
echo '{"timestamp":"2020-01-01T00:00:00Z","type":"event_msg","payload":{"type":"turn_complete","turn_id":"t","error":{"message":"Ask for access","codex_error_info":"gateway_spend_limit_exceeded"}}}' > "$S/rollout-2026-12-18T10-00-00-gw.jsonl"
SID=gw LIMITHIT="Ask your administrator for access" x 1 "an old limit record of the same session is not this run's" "finished=no" bash "$CX" read "$R" s9 "$W"
echo '{"timestamp":"2099-01-01T00:00:00Z","type":"event_msg","payload":{"error":{"codex_error_info":"gateway_spend_limit_exceeded","message":"Ask for access"},"type":"turn_complete","turn_id":"t"}}' >> "$S/rollout-2026-12-18T10-00-00-gw.jsonl"
SID=gw LIMITHIT="Ask your administrator for access" x 3 "a spend limit in the administrator's own words stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" s10 "$W"; bash "$CX" resume >/dev/null
# Records are read as JSON: the order of fields, a line cut in two, a tool's data, a window without a length, another file
echo '{"type":"event_msg","payload":{"rate_limits":{"spend_control_reached":true,"limit_id":null},"type":"token_count"},"timestamp":"2026-12-18T09:00:00Z"}' >> "$F"; lim "fields in another order" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
echo '{"timestamp":"2026-12-18T09:10:00Z","type":"event_msg","payload":{"type":"mcp_tool_call_end","invocation":{"arguments":{"type":"token_count","rate_limits":{"limit_id":null,"spend_control_reached":true},"note":"more"}}}}' >> "$F"
lim "a tool's data that looks like a usage record is ignored" "the user let Codex run again"; n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] || { echo "FAIL: stopped by a tool's data"; fail=1; }
rec 2026-12-18T09:20:00Z "$(win 90.0 $soon null)" >> "$F"; lim "90% of a window without a length" "step 3"
rec 2026-12-18T09:30:00Z "$(win 100.0 $soon null)" >> "$F"; lim "100% of a window without a length" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
G="$S/rollout-c.jsonl"; rec 2026-12-18T09:40:00Z "$(win 100.0 $soon)" > "$G"; pre='{"timestamp":"2026-12-18T09:41:00Z","type":"response_item","payload":{"text":"'
pad=$((400001 - $(wc -c < "$G") - ${#pre} - 4)); { printf '%s' "$pre"; head -c $pad /dev/zero | tr '\0' x; echo '"}}'; } >> "$G"
n=$((n+1)); [ "$(wc -c < "$G" | tr -d ' ')" = 400001 ] || { echo "FAIL: the cut-line test file is $(wc -c < "$G") bytes"; fail=1; }
lim "a record whose first byte is cut off still counts" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null; rec 2026-12-18T09:50:00Z "$(win 20.0 $soon)" >> "$F"; lim "back on pace" "step 0"
rec 2026-12-18T09:55:00Z "$(win 100.0 $soon)" > "$S/rollout-d.jsonl"; perl -e 'utime(time - 2 * 86400, time - 2 * 86400, $ARGV[0])' "$S/rollout-d.jsonl"
lim "a newer record in a file not touched today" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null; rec 2026-12-18T09:59:00Z "$(win 20.0 $soon)" >> "$F"
rec 2026-12-18T10:10:00Z null null false codex_other '"workspace_member_usage_limit_reached"' >> "$F"; lim "a workspace limit reported with another bucket" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
rec 2026-12-18T10:20:00Z "$(win 99.1 $soon 300)" >> "$F"; lim "99.1% is not shown as 100%" "5 hours: 99% used"; lim "and is step 3, not the limit" "step 3"
t ok "and a run may start with the user's OK" env CX_LOW_OK=self bash "$CX" read "$R" s11 "$W"
A="$HOME/.codex/archived_sessions"; mkdir -p "$A"; rec 2026-12-18T10:30:00Z "$(win 100.0 $soon)" > "$A/rollout-e.jsonl"; lim "a record in an archived session" "CODEX IS STOPPED"; bash "$CX" resume >/dev/null
;;
plans|transfer|resets|choice)
mkdir -p "$S"
rec 2026-12-18T10:40:00Z "$(win 20.0 $soon)" >> "$F"
if [ "$4" = plans ]; then
# Plans
pl "plans not saved" "plans: not set"; pl "plan that Codex reports" "ChatGPT plan as: plus"
printf "$good" > "$H/plans.md"; pl "saved plans" "plans: ok"; pl "shows the file" "tighter: codex"; pl "asks for the missing plan name" "Add this line now: codex_reports: plus"
printf "tighter:\r\n${good}" > "$H/plans.md"; pl "an empty second line for one answer" "'tighter:' must be there once, with a value (found 2)"
printf "$good" | sed 's/^claude_plan: big/claude_plan:/' > "$H/plans.md"; pl "a line with no value" "'claude_plan:' must be there once, with a value"; printf "$good" > "$H/plans.md"
x 0 "plans without Git or Codex" "plans: ok" env PATH="/usr/bin:/bin" bash "$CX" plans
printf "${good}codex_reports: plus\r\n" > "$H/plans.md"; pl "same plan as when saved" "plans: ok"
printf "${good}codex_reports: pro\r\n" > "$H/plans.md"; pl "the ChatGPT plan changed" "plans: changed"
printf "${good}tighter: claude\r\n" > "$H/plans.md"; pl "two answers for one line" "'tighter:' must be there once, with a value (found 2)"
printf 'claude_plan: big\nchatgpt_plan: plus\ntighter: maybe\nbudget: Max quality\nlead: Auto\n' > "$H/plans.md"; pl "bad tighter" "'tighter:' must be one of"; pl "missing model" "'claude_model:' must be there once"
out=$(bash "$CX" plans 2>&1); n=$((n+1)); grep -q "'budget:'\|'lead:'" <<< "$out" && { echo "FAIL: good lines refused -> $out"; fail=1; }
printf "${good}codex_reports: plus\r\n" | sed 's/Supervisor/Planner/' > "$H/plans.md"; pl "Planner is a lead mode" "plans: ok"
printf "${good}codex_reports: plus\r\ncodex_out: maybe\r\n" > "$H/plans.md"; pl "bad codex_out" "'codex_out:' must be one of: ask|carry-on"
printf "${good}codex_reports: plus\r\ncodex_out: ask\r\n" > "$H/plans.md"; pl "codex_out: ask" "plans: ok"
printf "${good}codex_reports: plus\r\ncodex_run_to: 70\r\nclear_jobs: Codex\r\n" > "$H/plans.md"; pl "codex_run_to and clear_jobs" "plans: ok"
printf "${good}codex_reports: plus\r\ncodex_run_to: 90\r\nclear_jobs: both\r\n" > "$H/plans.md"; pl "bad codex_run_to" "'codex_run_to:' must be one of"; pl "bad clear_jobs" "'clear_jobs:' must be one of: claude|codex"
fi
# Two accounts: a second Codex folder named in plans.md. Each run uses the account that comes first, or the other one when that is out.
export A="$T/args"; BK="$T/backup home"; BS="$BK/sessions/2026/12/18"; mkdir -p "$BS"; rm -f "$H/codex-stopped.md" "$H/codex-resumed.txt"; HIT="You've hit your usage limit. Try again later."
two() { printf "${good}codex_reports: plus\ncodex_backup: $BK\n$1" > "$H/plans.md"; }
# usage <main|backup> <percent> <reset time>: that account's usage record, always newer than the last one.
hour=1000; usage() { local f=$F; [ "$1" = main ] || f="$BS/rollout-k.jsonl"; hour=$((hour+1)); rec "2026-12-18T${hour:0:2}:${hour:2:2}:00Z" "$(win $2 $3)" >> "$f"; }
fresh() { rm -f "$H"/codex-out-*.txt "$H/codex-account.txt" "$H/codex-stopped.md" "$H/codex-resumed.txt"; usage main 20.0 $soon; usage backup 5.0 $soon; }
for b in k1 k2 k3 k4 k5 k6 k7 k8 k9 m1 m2 m3 m4 m5 m6 m7 m8 m9 m10 o1 o2 o3 o4 o5 o6 o7 o8 o9; do { echo "brief of $b"; B; } > "$R/$b-brief.md"; done
if [ "$4" = plans ]; then
printf "${good}codex_reports: plus\ncodex_backup: relative/folder\n" > "$H/plans.md"; pl "a backup folder that is not a full path" "must be a full path"
printf "${good}codex_reports: plus\ncodex_backup: $T/none\n" > "$H/plans.md"; pl "a backup folder that does not exist" "does not exist"
printf "${good}codex_reports: plus\ncodex_backup: $HOME/.codex\n" > "$H/plans.md"; pl "the main folder as backup" "the main account's own Codex folder"
printf "${good}codex_reports: plus\ncodex_first: backup\n" > "$H/plans.md"; pl "codex_first without a second account" "needs a codex_backup line"
two "codex_first: second\n"; pl "a bad codex_first" "'codex_first:' must be one of: main|backup"
two; pl "a second account" "The main account comes first, and runs use the main account now"
echo same > "$BK/auth.json"; echo same > "$HOME/.codex/auth.json"; pl "the same sign-in in both folders" "same sign-in"; echo other > "$BK/auth.json"; pl "two sign-ins" "plans: ok"
x 0 "account, on main" "account: main. The main account comes first" bash "$CX" account; x 0 "check names both accounts" "both accounts are signed in" bash "$CX" check
rm -f "$HOME/.codex/archived_sessions"/*.jsonl; rm "$F"; fresh
lim "limits shows the other account" "the backup account, not in use"; lim "its usage" "week: 5% used"
t ok "a run on the main account" bash "$CX" read "$R" k1 "$W"; logged "account in the log" ",k1,read,.*,main,1[.0-9]*,[^,]*$"
n=$((n+1)); head -1 "$H/runs-log.csv" | grep -q ",claude,account,version,answers$" || { echo "FAIL: no account column -> $(head -1 "$H/runs-log.csv")"; fail=1; }
# panel and set, which the control panel uses. panel changes nothing, so the folder is the same before and after.
pan() { out=$(bash "$CX" panel 2>&1); n=$((n+1)); grep -qE -- "$2" <<< "$out" || { echo "FAIL: panel, $1 -> $out"; fail=1; }; }
before=$(cd "$H" && ls -R | cksum); pan "both accounts" $'^account\tmain\tok\tmain\tauto\tyes$'; pan "main's usage" $'^usage\tmain\t'; pan "the backup's window" $'^window\tbackup\t10080\t5\t[0-9]*\t[0-9]+\tlive$'; pan "its end" '^end$'
n=$((n+1)); [ "$before" = "$(cd "$H" && ls -R | cksum)" ] || { echo "FAIL: panel changed the folder"; fail=1; }
bash "$CX" account backup >/dev/null; pan "the user's choice" $'^account\tbackup\tok\tbackup\tchosen\t'; bash "$CX" account auto >/dev/null; usage main 100.0 $soon; pan "main is out" $'^usage\tmain\t4\t[0-9]+\tno\tno$'; pan "so the backup is in use" $'^account\tbackup\tok\tmain\tauto\t'
n=$((n+1)); [ ! -e "$H/codex-stopped.md" ] && [ ! -e "$H/codex-out-main.txt" ] || { echo "FAIL: panel saved something about the accounts"; fail=1; }; fresh
# One line per finished task, whoever built it, with this Claude session's own tokens.
P1="$H/runs/piece-one"; P2="$H/runs/piece-two"; C="$T/claude-config"; mkdir -p "$P1" "$P2" "$C/projects/some-project/sess-1/subagents"; now=$(date +%s)
x 0 "a task begins" "started: piece-one" env CLAUDE_CODE_SESSION_ID=sess-1 bash "$CX" piece start "$P1"; t no "a task begins twice" "already started" bash "$CX" piece start "$P1"
printf 'start: %s\nsession: sess-1\n' $((now - 600)) > "$P1/piece.txt"; day=$(sed 's/,.*//' <<< "$(tail -n 1 "$H/runs-log.csv")"); cp "$H/runs-log.csv" "$T/log.keep"
echo "$day,piece-one,fix,fix,high,m,7,0,yes,ok,1%,2%,n/a,n/a,codex,b,l,s,1000,Opus,main,1.0.0,n/a" >> "$H/runs-log.csv"; sleep 1; stamp=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
say() { echo "{\"type\":\"assistant\",\"timestamp\":\"$1\",\"message\":{\"id\":\"$2\",\"usage\":{\"input_tokens\":$3,\"cache_creation_input_tokens\":10,\"cache_read_input_tokens\":500,\"output_tokens\":$4}}}"; }
{ say 2020-01-01T00:00:00.000Z old 9999 9999; say "$stamp" a 1 5; say "$stamp" a 1 20; echo 'not json "output_tokens" "assistant"'; } > "$C/projects/some-project/sess-1.jsonl"; say "$stamp" b 2 30 > "$C/projects/some-project/sess-1/subagents/agent-x.jsonl"
piece() { env CLAUDE_CODE_SESSION_ID=${WHO:-sess-1} CLAUDE_CONFIG_DIR="$C" CX_CLAUDE=Opus CX_BUDGET="Two lanes" bash "$CX" piece done "$@"; }
t no "a piece with a value missing" "usage: cx.sh piece" piece "$P1" claude codex 1 1 0; t no "a piece with a wrong builder" "the builder must be" piece "$P1" me codex 1 1 0 no; t no "more confirmed than made" "more findings confirmed" piece "$P1" claude codex 1 2 0 no; t no "one number of findings" "two whole numbers" piece "$P1" claude codex n/a 2 0 no; t no "no start" "has no start" piece "$P2" claude codex 1 1 0 no
x 0 "a piece is recorded" ",b1," piece "$P1" claude codex 4 3 2 yes b1; n=$((n+1)); tail -n 1 "$H/pieces.csv" | grep -qE ',piece-one,b1,[^,]*,10,Two lanes,[^,]*,claude,codex,4,3,2,yes,1,1,7,1000,Opus,23,1000,50,no,[0-9.]+$' || { echo "FAIL: the piece's line -> $(tail -n 1 "$H/pieces.csv")"; fail=1; }
t no "a piece twice" "already in pieces.csv" piece "$P1" claude codex 4 3 2 yes; printf 'start: %s\nsession: sess-1\n' $((now - 60)) > "$P2/piece.txt"
WHO=sess-2 piece "$P2" codex claude n/a n/a 0 no > /dev/null; n=$((n+1)); tail -n 1 "$H/pieces.csv" | grep -qE ',piece-two,n/a,.*,codex,claude,n/a,n/a,0,no,0,0,0,0,Opus,n/a,n/a,n/a,n/a,[0-9.]+$' || { echo "FAIL: another session's tokens -> $(tail -n 1 "$H/pieces.csv")"; fail=1; }
mv "$T/log.keep" "$H/runs-log.csv"; rm -r "$P1" "$P2"
# A refused mode must leave even comments and line endings alone.
printf '# keep this comment\r\n' >> "$H/plans.md"
cp "$H/plans.md" "$T/plans.keep"
bad_mode() {
  cp "$T/plans.keep" "$H/plans.md"
  t no "set $1 with $2" "$1 must be one of" bash "$CX" set "$1" "$3"
  is "set $1 with $2 left plans intact" cmp "$T/plans.keep" "$H/plans.md"
}
bad_mode budget "two modes" $'Best value\nTwo lanes'
bad_mode budget "other text" $'Max quality\nother'
bad_mode budget "extra words" "Two lanes please"
bad_mode budget "a carriage return" $'Two lanes\r'
bad_mode lead "two modes" $'Auto\nPlanner'
bad_mode lead "other text" $'other\nLead'
bad_mode lead "extra words" "Auto please"
bad_mode lead "a carriage return" $'Planner\r'
# Even a successful writer can produce a bad replacement.
echo 'awk() { echo "budget: wrong"; }' > "$T/bad-replacement"
BASH_ENV="$T/bad-replacement" t no "check before replacing plans" "cannot write" bash "$CX" set budget "Two lanes"
is "bad replacement left plans intact" cmp "$T/plans.keep" "$H/plans.md"
echo 'awk() { echo "budget: Two lanes"; }' > "$T/bad-replacement"
BASH_ENV="$T/bad-replacement" t no "right mode but missing settings and comments" "cannot write" bash "$CX" set budget "Two lanes"
is "truncated replacement left plans intact" cmp "$T/plans.keep" "$H/plans.md"
printf 'budget: Best value\nbud\rget: Max quality\n' > "$T/duplicate"
cp "$T/duplicate" "$H/plans.md"
t no "duplicate budget after removing carriage returns" "must have one" bash "$CX" set budget "Two lanes"
is "duplicate refusal left plans intact" cmp "$T/duplicate" "$H/plans.md"
# Shift the chosen row after lookup, just as the writer starts.
echo 'awk() { cp "$EDIT" "$HOME/codex-handoff/plans.md" && command awk "$@"; }' > "$T/edit-plans"
for key in budget lead; do
  printf 'lead: Planner\nbudget: Best value\n' > "$H/plans.md"
  { echo '# added by another editor'; cat "$H/plans.md"; } > "$T/edited"
  mode="Two lanes"; [ "$key" != lead ] || mode=Auto
  EDIT="$T/edited" BASH_ENV="$T/edit-plans" t no "concurrent $key edit" "plans.md changed, try again" bash "$CX" set "$key" "$mode"
  is "set $key kept the concurrent edit" cmp "$T/edited" "$H/plans.md"
done
cp "$T/plans.keep" "$H/plans.md"
x 0 "mixed case budget" "budget: Max quality" bash "$CX" set budget "mAX QuaLity"
x 0 "mixed case lead" "lead: Planner" bash "$CX" set lead "pLaNNeR"
tr -d '\r' < "$T/plans.keep" | sed 's/^budget:.*/budget: Max quality/; s/^lead:.*/lead: Planner/' > "$T/plans.expected"
is "only the two modes changed, in their usual spelling" cmp "$T/plans.expected" "$H/plans.md"
x 0 "set two lanes" "budget: Two lanes" bash "$CX" set budget "two lanes"; x 0 "plans knows two lanes" "plans: ok" bash "$CX" plans; t no "set an unknown mode" "budget must be one of" bash "$CX" set budget "max"; t no "set another line" "usage" bash "$CX" set tighter claude; echo "budget: Best value" >> "$H/plans.md"; t no "set with two such lines" "must have one" bash "$CX" set budget Codex-first
rm "$H/plans.md"; t no "set with no plans" "not set up yet" bash "$CX" set lead Auto; mv "$T/plans.keep" "$H/plans.md"
else
  # The two distinct sign-ins and usage records left by the panel tests.
  two; echo same > "$HOME/.codex/auth.json"; echo other > "$BK/auth.json"
  rm "$F"; fresh
fi
case $4 in
transfer)
# A limit on one account: the same call goes on with the other one, here in the same conversation.
mkdir -p "$S"; { echo '{"type":"session_meta"}'; rec 2026-12-18T09:00:00Z "$(win 99.0 $soon)"; tok 2026-12-18T09:00:01Z 77; } > "$S/rollout-x-builder.jsonl"
echo half > "$W/half-done.txt"; echo secret > "$W/.env"; echo local > "$W/.env.local"; before=$(git -C "$W" status --porcelain --ignored)
LIMITIN=main LIMITHIT=$HIT x 0 "a limit on main: the run goes on with the backup" "in the same conversation" bash "$CX" build "$R" k2 "$W"; is "same conversation" grep -q -- "-s workspace-write resume builder .*k2.md" "$T/args"
starts k2 2
logged "the first part in the log" ",k2-part1,build,.*,limit,.*,main,1[.0-9]*,[^,]*$" 2; logged "the second part in the log" ",k2,build,.*,ok,.*,backup,1[.0-9]*,[^,]*$"
is "the first part's events are kept" grep -q "usage limit" "$R/k2-part1.jsonl"; is "the answer is under the run's name" test -s "$R/k2.md"; is "the run is told to look first" grep -q "look at git status" "$R/k2-carry.md"
is "no stop" test ! -e "$H/codex-stopped.md"; is "main is known to be out" test -s "$H/codex-out-main.txt"
is "the conversation was copied" test -s "$BS/rollout-x-builder.jsonl"; n=$((n+1)); ! grep -q 99 "$BS/rollout-x-builder.jsonl" && grep -q 77 "$BS/rollout-x-builder.jsonl" || { echo "FAIL: main's usage record went along, or the tokens did not"; fail=1; }
saved=refs/codex-handoff/self/k2; is "work so far is saved" git -C "$W" cat-file -e "$saved:half-done.txt"
is "the saved work excludes .env and .env.local" test "$(git -C "$W" ls-tree -r --name-only "$saved")" = half-done.txt
is "the worktree is as it was" test "$before" = "$(git -C "$W" status --porcelain --ignored)"; rm "$W/half-done.txt" "$W/.env" "$W/.env.local"
if [ "$2" = unix ]; then mkdir "$T/spy"; printf '#!/bin/sh\necho "$CODEX_HOME" > "%s/seen"\nexec "%s/bin/codex" "$@"\n' "$T" "$T" > "$T/spy/codex"; chmod +x "$T/spy/codex"
  PATH="$T/spy:$PATH" t ok "the next run uses the backup folder" bash "$CX" read "$R" k3 "$W"; n=$((n+1)); [ "$(cd "$(cat "$T/seen")" 2>/dev/null && pwd -P)" = "$(cd "$BK" && pwd -P)" ] || { echo "FAIL: CODEX_HOME -> $(cat "$T/seen")"; fail=1; }
else t ok "the next run uses the backup account" bash "$CX" read "$R" k3 "$W"; fi
logged "backup run in the log" ",k3,read,.*,5%,.*,backup,1[.0-9]*,[^,]*$"
x 0 "account, on backup" "account: backup. The main account comes first" bash "$CX" account; lim "limits on the backup account" "runs use the backup account"
# A fix goes on with the newest copy of its session, on whichever account it was.
sleep 1; echo '{"newer":1}' >> "$S/rollout-x-builder.jsonl"; CX_EXTRA_ROUND=k4 t ok "a fix of the other account's session" bash "$CX" fix "$R" k4 "$W" builder; logged "the fix ran on the backup" ",k4,fix,.*,backup,1[.0-9]*,[^,]*$"; is "with the newer copy" grep -q newer "$BS/rollout-x-builder.jsonl"
rm "$S/rollout-x-builder.jsonl" "$BS/rollout-x-builder.jsonl"
if [ "$2" = unix ]; then fresh; echo '{}' > "$S/rollout-x-builder.jsonl"
  NORESUME=missing LIMITIN=main LIMITHIT=$HIT x 0 "conversation not found: a new one goes on" "in a new conversation" bash "$CX" read "$R" k5 "$W"; is "with the brief" grep -q "brief of k5" "$R/k5-carry.md"
  is "the new conversation gets the last message before the limit" grep -q "Finished the first check" "$R/k5-carry.md"
  is "the failed resume's empty event file is kept" test -f "$R/k5-part2.jsonl"
  is "no events on a missing session" test ! -s "$R/k5-part2.jsonl"
  is "the failed resume's stderr is kept" grep -qF "no rollout found for thread id builder (code -32600)" "$R/k5-part2-stderr.txt"
  logged "the failed try in the log" ",k5-part2,read,.*,failed,.*,backup,1[.0-9]*,[^,]*$" 2
  starts k5 3
  is "the last start is fresh" grep -q "read-only --json .*/k5.md" <<< "$(tail -1 "$A")"
  for failure in started worked completed broken other mismatch event duplicate; do
    fresh; B > "$R/$failure-brief.md"
    NORESUME=$failure LIMITIN=main LIMITHIT=$HIT x 1 "resume: $failure" "work may already have been done" bash "$CX" build "$R" "$failure" "$W"
    starts "$failure" 2
    is "$failure: resumed the builder" grep -q " resume builder .*/$failure.md" "$A"
    is "$failure: original events" grep -q "usage limit" "$R/$failure-part1.jsonl"
    case "$failure" in
      other) message="stream disconnected"; is "other: no events" test ! -s "$R/$failure.jsonl" ;;
      mismatch) message="no rollout found for thread id builder2 (code -32600)"; is "mismatch: no events" test ! -s "$R/$failure.jsonl" ;;
      *) message="no rollout found for thread id builder (code -32600)"; is "$failure: resumed events" test -s "$R/$failure.jsonl" ;;
    esac
    is "$failure: stderr" grep -qF "$message" "$R/$failure-stderr.txt"
    is "$failure: brief" test "$(cat "$R/$failure-brief.md")" = "$(B)"
    is "$failure: resume instructions" grep -q "look at git status" "$R/$failure-carry.md"
    is "$failure: session" test -s "$BS/rollout-x-builder.jsonl"
    logged "$failure: failed resume" ",$failure,build,.*,failed,.*,backup,"
  done
  is "resumed work stays" grep -qx kept "$W/work.txt"
  # Block the copy even where chmod cannot deny access. The original session still exists.
  fresh; B > "$R/copy-brief.md"
  rm -f "$BS/rollout-x-builder.jsonl"; mkdir "$BS/rollout-x-builder.jsonl.cx-new"
  LIMITIN=main LIMITHIT=$HIT x 4 "cannot copy the session" "work may already have been done" bash "$CX" build "$R" copy "$W"
  starts copy 1
  is "original session stays" test -s "$S/rollout-x-builder.jsonl"
  is "original events stay" grep -q "usage limit" "$R/copy.jsonl"
  logged "only the main account ran" ",copy,build,.*,limit,.*,main,"
  rmdir "$BS/rollout-x-builder.jsonl.cx-new"; rm -f "$S/rollout-x-builder.jsonl"
fi
fresh; LIMITIN=main LIMITHIT=$HIT x 0 "no session file: a new conversation goes on" "in a new conversation" bash "$CX" read "$R" k6 "$W"
starts k6 2
fresh; LIMITHIT=$HIT x 3 "a limit on both accounts stops Codex" "CODEX IS STOPPED" bash "$CX" read "$R" k7 "$W"; is "stop reason" grep -q "the main account has no room either" "$H/codex-stopped.md"
starts k7 2
x 0 "resume with two accounts" "may run again, on the main account" bash "$CX" resume; t ok "a run on main again" bash "$CX" read "$R" k8 "$W"; logged "main again in the log" ",k8,read,.*,main,1[.0-9]*,[^,]*$"
fresh; usage backup 90.0 $soon; LIMITIN=main LIMITHIT=$HIT x 4 "the other account is at 85%: ask first" "Nothing is lost" bash "$CX" read "$R" k9 "$W"; is "not stopped" test ! -e "$H/codex-stopped.md"
;;
resets)
fresh; usage main 90.0 $soon; t ok "85% on one account, room on the other: no question" bash "$CX" read "$R" m1 "$W"
fresh; usage main 100.0 $soon; t ok "a full main record: the run uses the backup" bash "$CX" read "$R" m2 "$W"; logged "moved before the run" ",m2,read,.*,backup,1[.0-9]*,[^,]*$"
usage backup 100.0 $soon; x 3 "both records full" "CODEX IS STOPPED" bash "$CX" read "$R" m3 "$W"
fresh; usage main 100.0 $soon; usage backup 100.0 $soon; lim "limits stops Codex too when neither account has room" "CODEX IS STOPPED"; is "and saves that stop" grep -q "neither account has room" "$H/codex-stopped.md"
# Back to the account that comes first once its reset time has passed. The times are taken now: on a slow computer the start of these tests is minutes ago.
fresh; usage main 100.0 $(( $(date +%s) - 30 )); t ok "reset time passed under 5 minutes ago: still the backup" bash "$CX" read "$R" m4 "$W"; logged "went back too soon" ",m4,read,.*,backup,1[.0-9]*,[^,]*$"
usage main 100.0 $(( $(date +%s) - 600 )); lim "limits says that runs are back on main" "runs use the main account"
rec 2026-12-18T19:00:00Z "$(win 50.0 $soon)" "$(win 100.0 $(( $(date +%s) - 600 )) 300)" >> "$F"; lim "the full window decides, not the week's reset" "runs use the main account"
rec 2026-12-18T19:01:00Z "$(win 100.0 $(( $(date +%s) - 600 )))" >> "$F"; hour=1910
LIMITIN=main LIMITHIT=$HIT x 0 "main still out after its reset time: the run goes on with the backup" "went on with the backup account" bash "$CX" read "$R" m5 "$W"; logged "main was tried" ",m5-part1,read,.*,main,1[.0-9]*,[^,]*$" 2
t ok "the same reset time is not tried twice" bash "$CX" read "$R" m6 "$W"; logged "a second try for the same reset time" ",m6,read,.*,backup,1[.0-9]*,[^,]*$"
# The usual case: the last record before the limit reads 98% of the 5 hours. Its reset counts, not the week's. passed <new 5 hours' reset> <new week's>: time goes by, the record and the mark stay.
five=$(( $(date +%s) + 9000 )); passed() { for f in "$F" "$H/codex-out-main.txt"; do sed "s/\"resets_at\":$five}/\"resets_at\":$1}/; s/\"resets_at\":$week}/\"resets_at\":$2}/" "$f" > "$T/k" && cat "$T/k" > "$f"; done; five=$1; week=$2; }
fresh; week=$((soon + 1)); rec 2026-12-18T19:30:00Z "$(win 98.0 $five 300)" "$(win 47.0 $week)" >> "$F"; hour=1931
# Use these two switches to try both timeout statuses. The fake exits right away, with time for a third launch.
switch_at_limit() {
  if [ "$2" = unix ]; then
    echo '{}' > "$BS/rollout-x-builder.jsonl"
    NORESUME=$3 LIMITIN=main LIMITHIT=$HIT x 1 "$4: resume exits $3" "exit=$3 finished=no" bash "$CX" read "$R" "$1" "$W"
    is "resume on backup after $4" grep -q "went on with the backup account" <<< "$out"
    is "no new conversation after exit $3" test "$(grep -Fc "/$1.md " "$A")" = 2
  else LIMITIN=main LIMITHIT=$HIT x 0 "$4" "went on with the backup account" bash "$CX" read "$R" "$1" "$W"; fi
}
switch_at_limit m9 "$2" 124 "a limit at 98% of the 5 hours"; x 0 "out until the 5 hours reset" "account: backup" bash "$CX" account
passed $(( $(date +%s) - 600 )) $week; x 0 "back once the 5 hours have reset, with the week not over" "account: main" bash "$CX" account
switch_at_limit m10 "$2" 137 "still out after that reset"; x 0 "that reset is not tried twice" "account: backup" bash "$CX" account
passed $five $(( $(date +%s) - 400 )); x 0 "but the week's reset counts after it" "account: main" bash "$CX" account; fresh; hour=1940
usage main 3.0 $soon; t ok "a newer main record with room" bash "$CX" read "$R" m7 "$W"; logged "not back on main" ",m7,read,.*,main,1[.0-9]*,[^,]*$"
;;
choice)
hour=1940
# codex_first: backup, and the user's own choice above it
fresh; two "codex_first: backup\n"; pl "the second account first" "The backup account comes first, and runs use the backup account now"; sed 's/"plus"/"other_plan"/g' "$BS/rollout-k.jsonl" > "$T/k" && mv "$T/k" "$BS/rollout-k.jsonl"; pl "another plan on the second account is no change of plan" "plans: ok"; t ok "a run with the second account first" bash "$CX" read "$R" o1 "$W"; logged "not on the backup" ",o1,read,.*,backup,1[.0-9]*,[^,]*$"
LIMITIN=backup LIMITHIT=$HIT x 0 "a limit on the second account: the run goes on with main" "went on with the main account" bash "$CX" read "$R" o2 "$W"; logged "not on main" ",o2,read,.*,main,1[.0-9]*,[^,]*$"
usage backup 1.0 $soon; t ok "the second account has room again" bash "$CX" read "$R" o3 "$W"; logged "not back on the backup" ",o3,read,.*,backup,1[.0-9]*,[^,]*$"
x 0 "the user's own choice" "the main account comes first now" bash "$CX" account main; t ok "a run after it" bash "$CX" read "$R" o4 "$W"; logged "the choice was not followed" ",o4,read,.*,main,1[.0-9]*,[^,]*$"
x 0 "the choice shows" "by the user's choice" bash "$CX" account; x 0 "the choice ends" "plans.md decides again" bash "$CX" account auto; x 0 "back to plans.md" "account: backup" bash "$CX" account; x 2 "a wrong account name" "usage: cx.sh account" bash "$CX" account other
rm -rf "$BK"; x 0 "a backup folder that went away" "account: main, the only one" bash "$CX" account; t ok "runs go on with main" bash "$CX" read "$R" o5 "$W"; LIMITHIT=$HIT x 3 "and stop at its limit" "The second account was not used" bash "$CX" read "$R" o6 "$W"
;;
esac
;;
hooks)
mkdir -p "$S"
printf "${good}codex_reports: plus\n" > "$H/plans.md"; rec 2026-12-18T14:00:00Z "$(win 20.0 $soon)" > "$F"
# Every reference file the skill names exists, and every one that exists is named.
SK="$(dirname "$CX")"; for f in $(grep -o 'references/[a-z-]*\.md' "$SK/SKILL.md" | sort -u); do n=$((n+1)); [ -f "$SK/$f" ] || { echo "FAIL: SKILL.md names $f, which is missing"; fail=1; }; done
for f in "$SK"/references/*.md; do n=$((n+1)); grep -q "references/$(basename "$f")" "$SK/SKILL.md" || { echo "FAIL: SKILL.md never names $(basename "$f")"; fail=1; }; done
# A run that reaches a limit says only that Codex is stopped: no usage-step advice beside it.
B > "$R/s12-brief.md"; out=$(LIMITHIT="You hit your spend cap set in your workspace." bash "$CX" read "$R" s12 "$W" 2>&1); rc=$?; n=$((n+1)); [ $rc = 3 ] && grep -q "CODEX IS STOPPED" <<< "$out" && ! grep -q "cx: step " <<< "$out" || { echo "FAIL: advice beside a stop -> $out"; fail=1; }
# The hook that blocks Codex commands while Codex is stopped, and the line at session start.
G="$(dirname "$CX")/../../hooks"; hk() { want=$1; tool=$2; out=$(perl -MJSON::PP -e 'print JSON::PP->new->encode({tool_name => $ARGV[0], tool_input => {command => $ARGV[1]}})' "$tool" "$3" | bash "$G/codex-guard.sh" 2>&1); got=$?; n=$((n+1)); [ $got = $want ] || { echo "FAIL: hook: [$tool] $3 -> $got $out"; fail=1; }; }
cases() { while IFS='|' read -r want tool cmd; do hk "$want" "$tool" "$cmd"; done; }
rm -f "$H/codex-stopped.md"; hk 0 PowerShell 'codex exec -m x "hi"'; hk 0 PowerShell '& codex.cmd exec hi'
printf 'Codex stopped 2026-12-18T00:00Z\nWhy: a test\n' > "$H/codex-stopped.md"
lim "a stop without carry-on only waits" "After their OK: cx.sh resume"; n=$((n+1)); bash "$CX" limits 2>&1 | grep -q "carries on" && { echo "FAIL: carry-on without the setting"; fail=1; }
sl() { n=$((n+1)); out=$(echo '{}' | bash "$G/session-line.sh" 2>&1); grep -q -- "$2" <<< "$out" || { echo "FAIL: session line: $1 -> $out"; fail=1; }; }
nocarry() { n=$((n+1)); out=$(bash "$CX" limits 2>&1) && out2=$(echo '{}' | bash "$G/session-line.sh" 2>&1) && grep -q "CODEX IS STOPPED" <<< "$out" && grep -q "CODEX IS STOPPED" <<< "$out2" && ! grep -q "carries on" <<< "$out$out2" || { echo "FAIL: carry-on granted, or no answer: $1 -> $out $out2"; fail=1; }; }
notok() { n=$((n+1)); out=$(bash "$CX" plans 2>&1); grep -q "plans: incomplete" <<< "$out" || { echo "FAIL: plans accepted: $1 -> $out"; fail=1; }; }
printf "${good}codex_reports: plus\r\ncodex_out: carry-on\r\ncodex_out: ask\r\n" > "$H/plans.md"; nocarry "two lines that disagree"; notok "two lines that disagree"
printf "${good}codex_reports: plus\r\ncodex_out: carry-on\r\ncodex_out:\r\n" > "$H/plans.md"; nocarry "a second, empty line"
printf "${good}codex_reports: plus\r\nCODEX_OUT: carry-on\r\n" > "$H/plans.md"; nocarry "a key in capitals"
printf "${good}codex_reports: plus\r\ncodex_out: ask\r\n" > "$H/plans.md"; nocarry "ask"
printf "${good}codex_reports: plus\r\ncodex_out: ask\r\nCODEX_OUT: carry-on\r\n" > "$H/plans.md"; nocarry "ask, then carry-on in capitals"; notok "ask, then carry-on in capitals"
printf "${good}codex_reports: plus\r\nCodex_Out: ask\r\ncodex_out: carry-on\r\n" > "$H/plans.md"; nocarry "ask in mixed case, then carry-on"; notok "ask in mixed case, then carry-on"
printf "${good}codex_reports: plus\r\ncodex_out: carry-on\r\n\tcodex_out: ask\r\n" > "$H/plans.md"; nocarry "a second line after a tab"; notok "a second line after a tab"
printf "${good}codex_reports: plus\r\ncodex_out: carry-on\r\ncodex_out\t: ask\r\n" > "$H/plans.md"; nocarry "a second line with a tab before the colon"; notok "a second line with a tab before the colon"
rm "$H/plans.md"; n=$((n+1)); out=$(echo '{}' | bash "$G/session-line.sh" 2>&1); [ "$out" = "codex-handoff: CODEX IS STOPPED (Why: a test). Start no Codex run until the user says Codex may run again. Big, risky and creative work, and any task in Max quality, waits for the user." ] || { echo "FAIL: session line, stopped without plans -> $out"; fail=1; }
printf "${good}codex_reports: plus\r\ncodex_out: Carry-on\r\n" > "$H/plans.md"; pl "codex_out: carry-on" "plans: ok"; lim "a stop with carry-on says so" "so ordinary work carries on with Claude alone, marked as not reviewed by Codex. Big, risky and creative work, and any task in Max quality, waits for the user"
sl "stopped, with carry-on" "^codex-handoff: CODEX IS STOPPED (Why: a test).*so ordinary work carries on with Claude alone.*any task in Max quality, waits"
cases <<'CASES'
2|PowerShell|codex exec hello
2|PowerShell|& Codex.cmd exec "Review this diff"
2|PowerShell|codex.cmd 'exec' 'Review the diff'
2|PowerShell|C:\Users\me\AppData\Roaming\npm\codex.cmd exec hello
2|PowerShell|if (Test-Path brief.md) { codex.cmd exec hi }
2|PowerShell|cd C:\x; codex -c a=b exec -
2|PowerShell|bash C:\old\cx.sh read r n w
2|PowerShell|bash "C:\a b\cx.sh" build r n w
0|PowerShell|codex --version
0|PowerShell|codex login status
0|PowerShell|Get-Command codex -ErrorAction SilentlyContinue
0|PowerShell|Get-Content codex-notes.md | Select-String "codex exec"
0|PowerShell|git commit -m "document codex exec usage"
0|PowerShell|bash C:\x\cx.sh limits
0|PowerShell|Get-ChildItem $HOME\.codex\sessions
0|Bash|codex exec x
0|Bash|git status
CASES
n=$((n+1)); out=$(echo 'not json, codex exec' | bash "$G/codex-guard.sh" 2>&1); [ $? = 0 ] || { echo "FAIL: hook: input it can't read is left alone -> $out"; fail=1; }
n=$((n+1)); out=$(echo '{"tool_name":"PowerShell","tool_input":{"command":"codex exec x"}}' | bash "$G/codex-guard.sh" 2>&1); [ $? = 2 ] && grep -q "Codex is stopped (Why: a test)" <<< "$out" || { echo "FAIL: hook: message -> $out"; fail=1; }
# The hook file registers both scripts, for the events and tools they are written for.
n=$((n+1)); perl -MJSON::PP -e 'local $/; my $h = JSON::PP->new->decode(<STDIN>)->{hooks}; my ($p, $s) = ($h->{PreToolUse}[0], $h->{SessionStart}[0]);
  exit 1 unless $p->{matcher} eq "PowerShell" && $p->{hooks}[0]{command} =~ m{hooks/codex-guard\.sh$} && $s->{matcher} =~ /startup/ && $s->{hooks}[0]{command} =~ m{hooks/session-line\.sh$} && $s->{hooks}[0]{command} =~ /CLAUDE_PLUGIN_ROOT/;' < "$G/hooks.json" || { echo "FAIL: hooks.json does not register the two hooks as expected"; fail=1; }
# The stand-in codex that the session-start hook puts first on PATH: it refuses a run while Codex is stopped, lets
# harmless subcommands through, and otherwise hands over to the real codex without changing anything.
mkdir -p "$T/real"; printf '#!/bin/sh\necho "REAL $*"; exit 7\n' > "$T/real/codex"; chmod +x "$T/real/codex"
E="$T/env file"; rm -f "$E"; echo '{}' | CLAUDE_ENV_FILE="$E" bash "$G/session-line.sh" > /dev/null; echo '{}' | CLAUDE_ENV_FILE="$E" bash "$G/session-line.sh" > /dev/null
n=$((n+1)); [ "$(grep -c 'hooks/bin' "$E")" = 1 ] && grep -q '^export PATH=.*:"\$PATH"$' "$E" || { echo "FAIL: the session start writes the PATH line once -> $(cat "$E")"; fail=1; }
sd() { want=$1; why=$2; shift 2; out=$(PATH="$T/real:$PATH"; . "$E"; codex "$@" 2>&1); got=$?; n=$((n+1)); [ $got = $want ] && grep -qF -- "$why" <<< "$out" || { echo "FAIL: stand-in codex $* -> $got $out"; fail=1; }; }
sd 3 "Codex is stopped (Why: a test), so this Codex run was not started" exec hi
sd 3 "Codex is stopped" -c model=x exec -
sd 3 "Codex is stopped"
sd 3 "Codex is stopped" review
sd 7 "REAL --version" --version
sd 7 "REAL login status" login status
n=$((n+1)); out=$(PATH="$T/real:$PATH"; . "$E"; bash -c 'if true; then codex exec "from a nested shell"; fi' 2>&1); [ $? = 3 ] || { echo "FAIL: the stand-in also answers inside a nested shell -> $out"; fail=1; }
mv "$H/codex-stopped.md" "$T/stop.md"; sd 7 "REAL exec a b c" exec "a b" c; mv "$T/stop.md" "$H/codex-stopped.md"
n=$((n+1)); out=$(PATH="$(dirname "$(command -v bash)"):$(dirname "$(command -v sed)")"; . "$E"; mv "$H/codex-stopped.md" "$T/stop.md"; codex exec x 2>&1; echo "rc=$?"; mv "$T/stop.md" "$H/codex-stopped.md"); grep -q "was not found on PATH" <<< "$out" && grep -q "rc=127" <<< "$out" || { echo "FAIL: stand-in without a real codex -> $out"; fail=1; }
# Two plugin versions on PATH at once, as in a session resumed after an update. The older one hands over to any codex outside
# its own folder; in either order the real codex must be reached, and they must not call each other without end.
mkdir -p "$T/older" "$T/newer"; cp "$G/bin/codex" "$T/newer/codex"; grep -v '"# A stand-in for the codex program' "$G/bin/codex" > "$T/older/codex"; chmod +x "$T/older/codex" "$T/newer/codex"
for two in "$T/older:$T/newer" "$T/newer:$T/older"; do n=$((n+1)); out=$(PATH="$two:$T/real:$PATH" perl -e 'alarm 20; exec @ARGV' bash -c 'codex --version' 2>&1); [ $? = 7 ] && [ "$out" = "REAL --version" ] || { echo "FAIL: two stand-ins on PATH ($two) -> $out"; fail=1; }; done
# Older lines written after this version's line, as after a downgrade and back: the next session start puts this version first again.
mkdir -p "$T/v1/hooks/bin" "$T/v2/hooks/bin"; cp "$T/older/codex" "$T/v1/hooks/bin/"; cp "$T/older/codex" "$T/v2/hooks/bin/"; E2="$T/env two"; grep 'hooks/bin' "$E" > "$E2"
for v in v1 v2; do printf "export PATH='%s':\"\$PATH\"\n" "$T/$v/hooks/bin" >> "$E2"; done; for i in 1 2; do echo '{}' | CLAUDE_ENV_FILE="$E2" bash "$G/session-line.sh" > /dev/null; done
n=$((n+1)); out=$(PATH="$T/real:$PATH" E2="$E2" perl -e 'alarm 20; exec @ARGV' bash -c '. "$E2"; codex --version' 2>&1); [ $? = 7 ] && [ "$out" = "REAL --version" ] && [ "$(wc -l < "$E2")" -eq 4 ] || { echo "FAIL: two older stand-ins written after this one -> $out; $(cat "$E2")"; fail=1; }
# The same with two env files of one session, as after a change in the number of session-start hooks: the stale one is
# read before or after the current one. A file without a line of this plugin stays as it is.
EV="$T/session env"; mkdir -p "$EV"; echo 'export OTHER=1' > "$EV/sessionstart-hook-1.sh"
printf "export PATH='%s':\"\$PATH\"\n" "$T/v1/hooks/bin" "$T/v2/hooks/bin" > "$EV/sessionstart-hook-9.sh"; printf "export PATH='%s':\"\$PATH\"\n" "$T/v2/hooks/bin" "$T/v1/hooks/bin" > "$EV/sessionstart-hook-10.sh"
for i in 1 2; do echo '{}' | CLAUDE_ENV_FILE="$EV/sessionstart-hook-10.sh" bash "$G/session-line.sh" > /dev/null; done
for two in "9 10" "10 9"; do n=$((n+1)); out=$(PATH="$T/real:$PATH" EV="$EV" two="$two" perl -e 'alarm 20; exec @ARGV' bash -c 'for i in $two; do . "$EV/sessionstart-hook-$i.sh"; done; codex --version' 2>&1); [ $? = 7 ] && [ "$out" = "REAL --version" ] || { echo "FAIL: stand-in with two env files, read in the order $two -> $out"; fail=1; }; done
n=$((n+1)); out=$(cat "$EV"/*-9.sh | wc -l | tr -d ' ')/$(cat "$EV"/*-10.sh | wc -l | tr -d ' ')/$(cat "$EV"/*-1.sh); [ "$out" = "3/3/export OTHER=1" ] || { echo "FAIL: one line added per env file of this plugin, none to others -> $out"; fail=1; }
# States of such a file: its last line unfinished (a comment, a value), a folder of the same name from another plugin, a
# folder that is gone, Windows line ends, read-only. Nothing is damaged, nothing is said, and a second start adds nothing.
old="export PATH='$T/v1/hooks/bin':\"\$PATH\""; two="$old"$'\n'"export PATH='$T/v2/hooks/bin':\"\$PATH\""; mkdir -p "$T/other/hooks/bin"; echo x > "$T/other/hooks/bin/tool"; rm "$EV"/*
printf '%s\n# end' "$two" > "$EV/sessionstart-hook-1.sh"; printf '%s\nexport OTHER=1' "$two" > "$EV/sessionstart-hook-2.sh"
printf "export PATH='%s':\"\$PATH\"\n" "$T/other/hooks/bin" > "$EV/sessionstart-hook-3.sh"; printf "export PATH='%s':\"\$PATH\"\n" "$T/gone/hooks/bin" > "$EV/sessionstart-hook-4.sh"
printf '%s\r\n' "$old" > "$EV/sessionstart-hook-5.sh"; printf '%s\n' "$old" > "$EV/sessionstart-hook-6.sh"; chmod 444 "$EV/sessionstart-hook-6.sh"; printf 'export MINE=1' > "$EV/sessionstart-hook-7.sh"
cp "$EV/sessionstart-hook-3.sh" "$T/three"; cp "$EV/sessionstart-hook-4.sh" "$T/four"
for i in 1 2; do n=$((n+1)); out=$(echo '{}' | CLAUDE_ENV_FILE="$EV/sessionstart-hook-7.sh" bash "$G/session-line.sh" 2>&1); grep -qiE 'denied|session-line|no such' <<< "$out" && { echo "FAIL: the session start names an env file it can't use -> $out"; fail=1; }; [ $i = 2 ] || cat "$EV"/*.sh > "$T/first"; done
n=$((n+1)); cat "$EV"/*.sh | cmp -s - "$T/first" || { echo "FAIL: a second session start changes the env files"; fail=1; }
n=$((n+1)); cmp -s "$EV/sessionstart-hook-3.sh" "$T/three" && cmp -s "$EV/sessionstart-hook-4.sh" "$T/four" || { echo "FAIL: a file without a stand-in was changed"; fail=1; }
for i in 1 2 7; do n=$((n+1)); out=$(PATH="$T/real:$PATH" F="$EV/sessionstart-hook-$i.sh" perl -e 'alarm 20; exec @ARGV' bash -c '. "$F"; echo "${OTHER:-}${MINE:-}"; codex --version' 2>&1); case "$i" in 1) want=$'\n'"REAL --version" ;; *) want="1"$'\n'"REAL --version" ;; esac; [ "$out" = "$want" ] || { echo "FAIL: env file $i with an unfinished last line -> $out"; fail=1; }; done
n=$((n+1)); grep -c 'hooks/bin' "$EV/sessionstart-hook-5.sh" | grep -qx 2 || { echo "FAIL: an env file with Windows line ends"; fail=1; }; chmod 644 "$EV/sessionstart-hook-6.sh"
rm "$H/codex-stopped.md"; rm -f "$H"/codex-resumed.txt
printf 'date,task\n2026-12-18T07:36Z,t,r,read,xhigh,m,9,0,yes,ok,17%%,19%%,n/a,n/a,codex,b,l,s\n' > "$H/runs-log.csv"; sl "the week after the last run" "Codex's week was at 19% used after the last logged run (2026-12-18T07:36Z)"
printf 'date,task\n2026-12-18T07:36Z,t,r,read,xhigh,m,9,0,yes,ok,n/a,n/a,40%%,44%%,codex,b,l,s\n' > "$H/runs-log.csv"; sl "the 5-hour window when there is no week" "5-hour window was at 44% used"
rm "$H/plans.md"; n=$((n+1)); out=$(echo '{}' | bash "$G/session-line.sh" 2>&1); [ -z "$out" ] || { echo "FAIL: session line without plans must be silent -> $out"; fail=1; }
rm "$H/runs-log.csv"
;;
records)
mkdir -p "$S"
# Two records in one file with the newer time first: the newer one counts, as when every record was decoded.
{ rec 2026-12-18T23:00:02.000Z "$(win 100 $soon)"; rec 2026-12-18T23:00:01.000Z "$(win 99 $soon)"; } > "$S/rollout-order.jsonl"; lim "the newest record wins whatever the order in the file" "week: 100% used"
# The same with a long tool output between them, and with a second file whose record lies between the two in time, in
# both orders of the files: the reached limit must still be found.
big() { perl -e 'print q({"timestamp":"2026-12-18T22:00:00.000Z","type":"response_item","payload":{"text":") . ("x" x 401000) . qq("}}\n)'; }
rm "$H/codex-stopped.md"; { rec 2026-12-18T23:00:02.000Z "$(win 100 $soon)"; big; rec 2026-12-18T23:00:01.000Z "$(win 99 $soon)"; } > "$S/rollout-order.jsonl"; lim "a long output after the newest record" "week: 100% used"
for other in rollout-0.jsonl rollout-z.jsonl; do
  rm "$H/codex-stopped.md"; rec 2026-12-18T23:00:01.500Z "$(win 42 $soon)" > "$S/$other"
  { rec 2026-12-18T23:00:02.000Z "$(win 100 $soon)"; big; rec 2026-12-18T23:00:00.100Z "$(win 7 $soon)" null false other; } > "$S/rollout-order.jsonl"
  lim "a second file ($other) does not hide the reached limit" "week: 100% used"; rm "$S/$other"
done
rm "$S/rollout-order.jsonl" "$H/codex-stopped.md"; { rec 2026-12-18T23:00:01.500Z "$(win 41 $soon)"; rec 2026-12-18T23:00:01.900Z "$(win 42 $soon)"; rec 2026-12-18T23:00:01.200Z "$(win 43 $soon)"; } > "$S/rollout-order.jsonl"; lim "also within one second" "week: 42% used"; rm "$S/rollout-order.jsonl"
# Two records with the same time: the reached limit wins, in either order, and so does a spend cap.
O="$S/rollout-order.jsonl"
{ rec 2026-12-18T23:10:00.000Z "$(win 100 $soon)"; rec 2026-12-18T23:10:00.000Z "$(win 42 $soon)"; } > "$O"; lim "same time, the limit first" "week: 100% used"; rm "$H/codex-stopped.md"
{ rec 2026-12-18T23:10:00.000Z "$(win 42 $soon)"; rec 2026-12-18T23:10:00.000Z "$(win 100 $soon)"; } > "$O"; lim "same time, the limit last" "week: 100% used"; rm "$H/codex-stopped.md"
{ rec 2026-12-18T23:10:00.000Z "$(win 42 $soon)" null false codex '"workspace"'; rec 2026-12-18T23:10:00.000Z "$(win 42 $soon)"; } > "$O"; lim "same time, a reached limit named first" "The record says a limit or spend cap is reached"; rm "$H/codex-stopped.md"
# A record whose keys are written with \u escapes is still found, also when another file holds an older record.
rec 2026-12-18T23:10:01.500Z "$(win 42 $soon)" > "$S/rollout-0.jsonl"
echo '{"time\u0073tamp":"2026-12-18T23:10:02.000Z","meta":{"timestamp":"2026-12-18T23:10:00Z"},"type":"event_msg","payload":{"type":"token\u005fcount","rate_limits":{"limit_id":"codex","primary":'"$(win 100 $soon)"',"secondary":null}}}' > "$O"
lim "a record written with escapes" "week: 100% used"; rm "$H/codex-stopped.md" "$S/rollout-0.jsonl"
# A compressed file that can't be unpacked and is newer than the best record: the step is unknown, not the older one.
rec 2026-12-18T23:10:03.000Z "$(win 20 $soon)" > "$O"; echo "not zstd data" > "$S/rollout-bad.jsonl.zst"; touch -t 203001010000 "$S/rollout-bad.jsonl.zst"
lim "an unreadable newer file is named" "1 newer session file(s) could not be read to the end"; lim "and makes the step unknown" "step unknown"
rm "$S/rollout-bad.jsonl.zst" "$O"

# An open chat keeps running its original copy after an update.
unset CX_PIN
cache="$T/plugin cache/codex-handoff"; rel=skills/codex-handoff/cx.sh
install_copy() {
  mkdir -p "$cache/$1/skills/codex-handoff" "$cache/$1/.claude-plugin" &&
    cp "$CX" "$cache/$1/$rel" &&
    printf '{"version":"%s"}\n' "$1" > "$cache/$1/.claude-plugin/plugin.json"
}
install_copy 1.9.0 || exit 1
old="$cache/1.9.0/$rel"
full=$(cd "$cache" && { pwd -W 2>/dev/null || pwd -P; })
case "$(uname)" in MINGW*|MSYS*) old=$(cygpath -w "$old") ;; esac
bash "$CX" limits > "$T/baseline" || exit 1
check_limits() {
  bash "$2" limits > "$T/stdout" 2> "$T/stderr"; got=$?
  n=$((n+1))
  [ "$got" = 0 ] && cmp -s "$T/baseline" "$T/stdout" && cmp -s "$T/expected" "$T/stderr" ||
    { echo "FAIL: $1 -> $got, stderr: $(cat "$T/stderr"), stdout: $(cat "$T/stdout")"; fail=1; }
}
: > "$T/expected"
check_limits "only the running version" "$old"
install_copy 1.8.9 || exit 1
check_limits "only older versions" "$old"
for v in 2.0.0 2.0.1 2.0.2 2.0.3; do install_copy "$v" || exit 1; done
rm "$cache/2.0.0/$rel" "$cache/2.0.1/.claude-plugin/plugin.json"
echo '{"version":"2.0.2"' > "$cache/2.0.2/.claude-plugin/plugin.json"
echo '{"version":"2.0.4"}' > "$cache/2.0.3/.claude-plugin/plugin.json"
check_limits "incomplete, broken or mismatched installs" "$old"
install_copy 1.9.1 && install_copy 1.10.0 || exit 1
CX_PIN=1 check_limits "pinned" "$old"
install_copy checkout || exit 1
echo '{"version":"1.9.0"}' > "$cache/checkout/.claude-plugin/plugin.json"
check_limits "copy outside a version folder" "$cache/checkout/$rel"
echo '{}' > "$cache/1.9.0/.claude-plugin/plugin.json"
check_limits "unknown running version" "$old"
install_copy 1.9.0 || exit 1
notice="cx: running codex-handoff 1.9.0. Newer version 1.10.0 installed. For the next call use \"$full/1.10.0/$rel\""
printf '%s\n' "$notice" > "$T/expected"
check_limits "1.10 beats 1.9, one line on stderr only" "$old"
case "$(uname)" in MINGW*|MSYS*)
  check_limits "Windows script name with different case" "$full/1.9.0/skills/codex-handoff/CX.SH"
  check_limits "Windows folders with different case" "$full/1.9.0/Skills/CODEX-HANDOFF/cx.sh"
esac
cache="$T/large versions/codex-handoff"
install_copy 1.0.2147483647 && install_copy 1.0.2147483648 || exit 1
full=$(cd "$cache" && { pwd -W 2>/dev/null || pwd -P; })
printf 'cx: running codex-handoff 1.0.2147483647. Newer version 1.0.2147483648 installed. For the next call use "%s"\n' "$full/1.0.2147483648/$rel" > "$T/expected"
check_limits "patch above the signed 32-bit limit" "$cache/1.0.2147483647/$rel"
for mode in build fix; do
  session=; [ "$mode" != fix ] || session=builder
  t no "$mode still rejects a missing brief" "missing or empty brief" bash "$old" "$mode" "$R" missing "$W" ${session:+"$session"}
  is "$mode gives the notice first" test "${out%%$'\n'*}" = "$notice"
done
mkdir -p "$T/backup"
printf 'codex_backup: %s\n' "$T/backup" > "$H/plans.md"
LIMITIN=main LIMITHIT="You've hit your usage limit." x 0 "read switches accounts" "went on with the backup account" bash "$old" read "$R" a "$R"
is "one notice across both launches" test "$(grep -Fxc "$notice" <<< "$out")" = 1
logged "the original script still ran" ',a,read,.*,backup,1\.9\.0,'
;;
restart)
# restart-check, in a folder of its own. A stand-in for the process list (ps, or powershell.exe on Windows) prints the
# file $PSOUT, so the result does not depend on what else runs on this computer.
RC="$T/rc"; mkdir -p "$RC/runs/t0" "$RC/runs/t1"; printf '#!/bin/sh\ncase "$0" in *ps) echo "1 init" ;; esac\n[ -z "$PSOUT" ] || cat "$PSOUT"\nexit ${PSRC:-0}\n' > "$T/bin/ps"; cp "$T/bin/ps" "$T/bin/powershell.exe"; chmod +x "$T/bin/ps" "$T/bin/powershell.exe"
clear_line="cx: restart: No active Codex run found. This is no guarantee. Check the Codex app and other terminals for work in progress before restarting."
limited_line="cx: restart: Limited check. Processes could not be listed. No active Codex run found. This is no guarantee. Check the Codex app and other terminals for work in progress before restarting."
wait_line="cx: restart: WAIT. A restart now would cut off Codex."
rc() {
  local label=$1 expected=$2
  shift 2
  t ok "$label" env CODEX_HANDOFF_HOME="$RC" bash "$CX" restart-check "$@"
  local first=${out%%$'\n'*}
  is "restart-check, $label: expected '$expected', got '$first'" test "$first" = "$expected"
  not "SAFE"
}
yes() { n=$((n+1)); grep -qF -- "$1" <<< "$out" || { echo "FAIL: restart-check, $desc: no '$1' in: $out"; fail=1; }; }
not() { n=$((n+1)); ! grep -qF -- "$1" <<< "$out" || { echo "FAIL: restart-check, $desc: '$1' in: $out"; fail=1; }; }
aged() { perl -e '$t = time - shift; utime $t, $t, @ARGV' "$@"; }
rc "nothing ever ran" "$clear_line"; yes "No task had a Codex run"
PSRC=1 rc "no process list" "$limited_line"
echo "read /w/t0" > "$RC/runs/t0/a-run.txt"; echo 0 > "$RC/runs/t0/a-exit.txt"
rc "a finished run" "$clear_line"; yes "No Codex run of task t0 was cut off: the last one, 'a', finished with exit 0"
rc "hours given" "$clear_line" 0; yes "No task had a Codex run in the last 0 hours"
t no "restart-check with a bad number" "usage: cx.sh restart-check" env CODEX_HANDOFF_HOME="$RC" bash "$CX" restart-check soon; not "SAFE"
echo "build /w/t1" > "$RC/runs/t1/b-run.txt"
rc "a run in its first minute" "$wait_line"; yes "t1 / b (build) in /w/t1"; yes "does not count the runs in progress"
aged 600 "$RC/runs/t1/b-run.txt"
rc "an open run that nothing works on" "$clear_line"; yes "Cut off earlier"; yes "Codex run 'b' of task t1 was cut off"; not "In progress"
PSRC=1 rc "the same without a process list" "$wait_line"; yes "at most 80 min more"
printf '%s\n' '4242 C:\x\codex.exe exec -m m --json -o D:\any\runs\t1\b.md -' > "$T/ps1"
PSOUT="$T/ps1" rc "its process is alive" "$wait_line"; yes "In progress"; not "belong to no open run"; not "Cut off earlier"
printf '%s\n' '77 /usr/bin/codex exec -m z' > "$T/ps2"
PSOUT="$T/ps2" rc "another Codex process" "$wait_line"; yes "belong to no open run"; yes "pid 77"; yes "Cut off earlier"
aged 10800 "$RC/runs/t1/b-run.txt"
PSRC=1 rc "past its time limit, no process list" "$limited_line"; yes "Cut off earlier"
aged 700000 "$RC/runs/t1/b-run.txt"
rc "an old open run" "$clear_line"; yes "1 open run(s) older than 7 days"; not "Cut off earlier"
echo stop > "$RC/codex-stopped.md"; rc "while Codex is stopped" "$clear_line"; yes "stays stopped after a restart"
n=$((n+1)); [ "$(cd "$RC" && find . -type f | sort | tr '\n' ' ')" = "./codex-stopped.md ./runs/t0/a-exit.txt ./runs/t0/a-run.txt ./runs/t1/b-run.txt " ] || { echo "FAIL: restart-check wrote files: $(cd "$RC" && find . -type f)"; fail=1; }
rm "$T/bin/ps" "$T/bin/powershell.exe" "$RC/codex-stopped.md"; hash -r
# The real process list, where the fake Codex is a shell script that shows up in it (not on Windows).
if [ "$2" = unix ] && ! (pwd -W) >/dev/null 2>&1; then
  aged 300 "$RC/runs/t1/b-run.txt"; SID=hang "$T/bin/codex" exec --json -o "$RC/runs/t1/b.md" - </dev/null >/dev/null 2>&1 & live=$!; sleep 1
  rc "a live process, really listed" "$wait_line"; yes "In progress"; yes "t1 / b (build)"; kill $live 2>/dev/null; wait $live 2>/dev/null
fi
;;
deadline)
if [ "$2" = unix ]; then
  # Time the hung command, including the grace period. Sign-in and logging can take seconds in Git Bash.
  sed 's/limit=1800/limit=2/
       s|^  limited "\$secs"|  start=$SECONDS; &|
       s|^  if \[ "\$rc" = 3 \] && \[ ! -e|  echo "$((SECONDS - start))" > "$run/elapsed"; &|' "$CX" > "$T/short.sh"
  SID=hang bash "$T/short.sh" read "$R" i "$R" >/dev/null
  s=$(cat "$R/elapsed"); x=$(cat "$R/i-exit.txt"); n=$((n+1))
  { [ "$x" = 124 ] || [ "$x" = 137 ]; } && [ "$s" -lt 15 ] || { echo "FAIL: time limit: exit $x after ${s}s"; fail=1; }
fi
;;
answers)
: > "$A"
# The answer form: what Codex is told, and what the script says about its answer.
A2() { printf '%s\n' "text" "ANSWERS" "$@"; }
br() { { echo "brief of $1"; echo "$2"; } > "$R/$1-brief.md"; }
out=$(bash -c 'exit 0'); is2() { d=$1; shift; n=$((n+1)); "$@" >/dev/null 2>&1 || { echo "FAIL: $d -> $out"; fail=1; }; }
says() { n=$((n+1)); grep -qF -- "$1" <<< "$out" || { echo "FAIL: answers, $desc: no '$1' in: $out"; fail=1; }; }
saysnot() { n=$((n+1)); ! grep -qF -- "$1" <<< "$out" || { echo "FAIL: answers, $desc: '$1' in: $out"; fail=1; }; }
# Feed the real checker a list directly, even on disks that cannot hold both spellings.
sed -n '/^form() {/,/"\$@"; }$/p' "$CX" > "$T/form.sh"
. "$T/form.sh"
check_fix() {
  desc=$1; shift
  A2 "$@" > "$T/report"
  out=$(form check fix 1 "$T/report" "$T/changes")
}
printf '%s\n' src/Item.js src/item.js > "$T/changes"
check_fix "exact spelling wins" '1 | fixed | src/item.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: src/Item.js."
check_fix "exact spelling after a Windows folder" '1 | fixed | C:\repo\src\item.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: src/Item.js."
check_fix "exact spelling after a Unix folder and before a line range" '1 | fixed | /repo/src/item.js:3-6 | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: src/Item.js."
check_fix "neither spelling matches exactly" '1 | fixed | src/ITEM.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: src/Item.js, src/item.js."
check_fix "a written wildcard can name both" '1 | fixed | src/*.js | tested'
says "every file this round changed is named by an answer (2)"
check_fix "a leading wildcard survives" '1 | fixed | *.js | tested'
says "every file this round changed is named by an answer (2)"
printf '%s\n' a/shared.js b/shared.js src/only.js lib/win.js > "$T/changes"
check_fix "only the short shared name is ambiguous" '1 | fixed | shared.js, only.js, C:\repo\lib\WIN.js:7 | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: a/shared.js, b/shared.js."
printf '%s\n' item.js a/src/item.js > "$T/changes"
check_fix "a shortened path could also have a folder in front" '1 | fixed | src/item.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: item.js, a/src/item.js."
check_fix "a literal path wins over a longer suffix match" '1 | fixed | item.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: a/src/item.js."
printf '%s\n' item.js src/Item.js > "$T/changes"
check_fix "different repository paths can both end a full path" '1 | fixed | /repo/src/item.js | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: item.js, src/Item.js."
printf '%s\n' _config.yml _Config.yml > "$T/changes"
check_fix "a leading underscore belongs to the file" '1 | fixed | _config.yml | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: _Config.yml."
echo src/foo.js > "$T/changes"
check_fix "a bold code span names a file" '1 | fixed | **`src/foo.js`** | tested'
says "every file this round changed is named by an answer (1)"
for path in 'SRC/FOO.JS' '` src/foo.js `' '** ` src/foo.js:7 ` **' '` **src/foo.js** `:3-6'; do
  check_fix "one unambiguous name: $path" "1 | fixed | $path | tested"
  says "every file this round changed is named by an answer (1)"
done
printf '%s\n' src/a.css src/b.css src/b.css.map > "$T/changes"
for list in '**src/a.css, src/b.css**' '`src/a.css, src/b.css`' '`src/a.css`, `src/b.css`'; do
  check_fix "one wrapper around a list: $list" "1 | fixed | $list | tested"
  says "CHANGED, BUT NO ANSWER NAMES IT: src/b.css.map."
done
printf '%s\n' 'src/two words.js' src/twowords.js > "$T/changes"
check_fix "padding is removed but a space inside a filename stays" '1 | fixed | ` src/two words.js ` | tested'
says "CHANGED, BUT NO ANSWER NAMES IT: src/twowords.js."

echo stray.txt > "$T/changes"
for why in '**n/a** |' 'N/A.' '(none)' '—'; do
  check_fix "placeholder in other" "| other | changed | stray.txt | $why"
  says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt."
  check_fix "placeholder in a numbered answer" "| 1 | fixed | stray.txt | $why"
  says "0/1"; says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt."
done
check_fix "a reason in another alphabet" '1 | fixed | stray.txt | проверено'
says "1/1"; says "every file this round changed is named by an answer (1)"
for extra in 'skipped | stray.txt |' 'skipped | stray.txt | unrelated' 'changed | stray.txt |' 'changed | stray.txt | n/a' 'changed | | regenerated'; do
  check_fix "invalid other: $extra" '1 | fixed | main.txt | tested' "other | $extra"
  says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt."
done
check_fix "valid other" '1 | fixed | main.txt | tested' 'other | changed | stray.txt | regenerated the list'
says "every file this round changed is named by an answer (1)"
for point in '1 | maybe | stray.txt | tested' '1 | fixed | stray.txt | none'; do
  check_fix "invalid point: $point" "$point"
  says "0/1"; says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt."
done
check_fix "a valid but untested fix" '1 | not checked | stray.txt | no browser'
says "not checked: 1"; says "every file this round changed is named by an answer (1)"
printf '%s\n' stray.txt main.txt > "$T/changes"
check_fix "neither duplicate explains a file" '1 | fixed | stray.txt | tested' '1 | fixed | main.txt | tested'
says "0/1"; says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt, main.txt."

ver=$(sed -n 's/.*"version": "\([^"]*\)".*/\1/p' "$(dirname "$CX")/../../.claude-plugin/plugin.json")
export SID=builder; echo brief > "$R/z1-brief.md"; was=$(wc -l < "$A"); t no "a build brief that names no points" "Answer each: 1-9, C1-C4" bash "$CX" build "$R" z1 "$W"
n=$((n+1)); [ "$(grep -c exec "$A")" = "$(head -n "$was" "$A" | grep -c exec)" ] && [ ! -e "$R/z1-run.txt" ] || { echo "FAIL: Codex was started without an 'Answer each:' line"; fail=1; }
br z1 "Answer each: 1-3, the rest"; t no "points that can't be read" "Not understood: the rest" bash "$CX" build "$R" z1 "$W"
printf 'Answer each: 1\nAnswer each: 2\n' > "$R/z1-brief.md"; t no "two such lines" "more than one" bash "$CX" build "$R" z1 "$W"
br z1 "Answer each: 3-1"; t no "a range the wrong way round" "Not understood: 3-1" bash "$CX" build "$R" z1 "$W"
echo brief > "$R/z2-brief.md"; t ok "a read brief needs no such line" bash "$CX" read "$R" z2 "$W"
if [ "$2" = unix ]; then
  br z1 "- **Answer each:** 1-3, C1 and B2.1."
  desc="a build with gaps"; out=$(STDIN="$T/told" ANSWER="$(A2 '1 | done | a.js | ran the test, 3 pass' '| 2 | Done | a.js | |' '**C1** | not checked | a.js | no browser here')" bash "$CX" build "$R" z1 "$W" 2>&1); says "answers: 1 of 5 points done. LOOK AT THESE FIRST"; says "no answer: 3, B2.1"; says "not checked: C1"; says "without a check or a reason: 2"
  logged "version and answers in the log" ",z1,build,.*,main,$ver,1/5$"; is2 "Codex is told the brief" grep -q "brief of z1" "$T/told"; is2 "and the points" grep -q "in this order: 1, 2, 3, C1, B2.1" "$T/told"; is2 "what it was told is kept" cmp "$T/told" "$R/z1-prompt.md"
  br z3 "Answer each: R1-R2"; desc="a full answer, with Windows line ends"; out=$(ANSWER="$(A2 'R1 | done | a.js | seen' 'R2: | done | b.js | seen' | sed 's/$/\r/')" bash "$CX" build "$R" z3 "$W" 2>&1); says "answers: 2 of 2 points done, each with a check named"; saysnot "LOOK AT"
  br z4 "Answer each: R1-R2"; desc="no form at all"; out=$(bash "$CX" build "$R" z4 "$W" 2>&1); x=$?; says "no answer: R1, R2"; is2 "the run itself is not refused" [ "$x" = 0 ]; logged "nothing answered in the log" ",z4,.*,0/2$"
  br z5 "Answer each: R1-R3"; desc="twice and in other words"; out=$(ANSWER="$(A2 'R1 | done | a | seen' 'R1 | not done | a | no' 'R2 | mostly done | a | seen' 'R3 | not done | - | out of time')" bash "$CX" build "$R" z5 "$W" 2>&1); says "in another form: R1, R2"; says "not done: R3"
  br z6 "Answer each: 1-2"; desc="a review"; out=$(ANSWER="$(A2 '1 | ok | a.js:3 | read it' '2 | problem | a.js | finding 1' '' 'VERDICT: STOP')" bash "$CX" read "$R" z6 "$W" 2>&1); says "answers: 1 of 2 points ok"; says "problem: 2"; saysnot "CHANGED"
  # What a fix changed is held against the files its answers name. The work before the round doesn't count, and nothing of the user's is touched.
  echo old > "$W/before.txt"; echo old > "$W/both.txt"; git -C "$W" add before.txt; mkdir -p "$W/src/x"; st=$(git -C "$W" status --short | grep before)
  br z7 "Answer each: 1-3"; desc="a fix that changed more than it names"
  out=$(CX_EXTRA_ROUND=z7 WRITES="both.txt src/x/new.js stray.txt .env" ANSWER="$(A2 '1 | fixed | [both.txt](/w/self/both.txt:4), new.js | the test fails without it' '2 | skipped | stray.txt | the finding is wrong: line 3 already checks it' '3 | fixed | nowhere.js | seen' )" bash "$CX" fix "$R" z7 "$W" builder 2>&1)
  x=$?; is2 "an unexplained file leaves the finished fix successful" [ "$x" = 0 ]
  says "answers: 2 of 3 points fixed"; says "skipped: 2"; says "CHANGED, BUT NO ANSWER NAMES IT: stray.txt."; says "z7-changes.diff"; is2 "the round's own diff" grep -q "^+builder" "$R/z7-changes.diff"; is2 "without env files" [ "$(grep -c '^diff.*\.env' "$R/z7-changes.diff")" = 0 ]; is2 "without earlier work" [ "$(grep -c before.txt "$R/z7-changes.diff")" = 0 ]
  is2 "the index is as it was" [ "$st" = "$(git -C "$W" status --short | grep before)" ]; rm -f "$W/.env"
  br z8 "Answer each: 1"; desc="a fix that names everything"; out=$(CX_EXTRA_ROUND=z8 WRITES="both.txt stray.txt" ANSWER="$(A2 '1 | fixed | both.txt | seen' 'other | changed | ./stray.txt | the list is made from it')" bash "$CX" fix "$R" z8 "$W" builder 2>&1); says "every file this round changed is named by an answer (2)"; says "1 of 1 points fixed"
  br z9 "Answer each: none"; desc="a fix without points"; out=$(CX_EXTRA_ROUND=z9 WRITES="stray.txt" bash "$CX" fix "$R" z9 "$W" builder 2>&1); says "z9-changes.diff"; saysnot "answers:"
  rm -rf "$W/before.txt" "$W/both.txt" "$W/stray.txt" "$W/src"; git -C "$W" reset -q
fi
# A build can name the files it may change. Bad lines must stop it before even the sign-in check.
bad_paths() {
  { B; printf 'May change: %s\n' "$1"; } > "$R/paths-brief.md"
  t no "bad May change: $1" "$2" bash "$CX" build "$R" paths "$W"
}
was=$(wc -l < "$A")
bad_paths '  ' 'empty'
bad_paths 'a, , b' 'empty'
bad_paths 'a,' 'empty'
bad_paths 'a, C:/x' 'relative'
bad_paths 'C:\x' 'relative'
bad_paths '/x' 'relative'
bad_paths '\\server\share' 'relative'
bad_paths 'a/../b' '..'
bad_paths 'a..b' '..'
bad_paths $'a\nMay change: b' 'more than one'
is2 "no call to Codex for invalid paths" [ "$was" = "$(wc -l < "$A")" ]
is2 "no run recorded for invalid paths" [ ! -e "$R/paths-run.txt" ]
t ok "read ignores invalid May change lines" bash "$CX" read "$R" paths "$W"
saysnot "allowed files"; saysnot "CHANGED OUTSIDE"
br quiet "Answer each: none"
WRITES=quiet.txt t ok "ordinary build stays quiet" bash "$CX" build "$R" quiet "$W"
saysnot "allowed files"; saysnot "CHANGED OUTSIDE"
br still $'Answer each: none\nMay change: src/'
t ok "nothing changed" bash "$CX" build "$R" still "$W"
says "cx: only allowed files changed."; saysnot "CHANGED OUTSIDE"
if [ "$2" = unix ]; then
  mkdir -p "$W/src/deep" "$W/src2" "$W/other"
  echo old > "$W/delete me"; echo prior > "$W/staged"; echo old > "$W/edit me"
  git -C "$W" add -- 'delete me' staged
  echo unstaged >> "$W/staged"; echo prior > "$W/untracked"
  echo ignored.txt > "$W/.gitignore"
  idx=$(git -C "$W" ls-files --stage)
  br paths1 $'Answer each: none\r\nMay change:  ./exact file , src/ , other, literal[1]  \r'
  CX_TEST_WRITE='edit me' CX_TEST_DELETE='delete me' WRITES='src/deep/new src2/new other/file literal1 ignored.txt' \
    t ok "added, edited and deleted outside" bash "$CX" build "$R" paths1 "$W"
  is2 "one complete list with literal paths, no earlier work" grep -Fxq 'cx: CHANGED OUTSIDE THE ALLOWED FILES: delete me, edit me, ignored.txt, literal1, other/file, src2/new.' <<< "$out"
  saysnot "only allowed files"
  is2 "deletion left alone" [ ! -e "$W/delete me" ]
  is2 "edit left alone" grep -qx new "$W/edit me"
  is2 "addition left alone" [ -s "$W/src2/new" ]
  is2 "index left alone" [ "$idx" = "$(git -C "$W" ls-files --stage)" ]
  br paths2 $'Answer each: 1\r\nMay change:  ./exact file , src/ , edit me  \r'
  CX_TEST_WRITE='exact file' CX_TEST_DELETE='edit me' WRITES=src/deep/new ANSWER="$(A2 '1 | done | exact file | seen')" \
    t ok "all changes covered" bash "$CX" build "$R" paths2 "$W"
  says "answers: 1 of 1 points done"; saysnot "CHANGED OUTSIDE"
  is2 "exact success line" grep -Fxq 'cx: only allowed files changed.' <<< "$out"
  br paths3 $'Answer each: none\nMay change: src/'
  out=$(NOANSWER=1 WRITES=staged bash "$CX" build "$R" paths3 "$W" 2>&1); x=$?
  is2 "a failed build stays failed" [ "$x" = 1 ]
  says "cx: CHANGED OUTSIDE THE ALLOWED FILES: staged."
fi
;;
*) exit 2 ;;
esac
printf '%s %s\n' "$n" "$fail" > "$root/$4.result"
)

# A new file claims a group, also on Bash 3.2 without wait -n. Not mkdir: on Ubuntu 26.04 (uutils) two workers that
# make the same folder at the same moment can both be told that it worked.
claim() { ( set -C; : > "$root/$1.claim" ) 2>/dev/null; }
worker() {
  local name
  for name in $groups; do
    if [ ! -e "$root/$name.claim" ] && claim "$name"; then
      mkdir "$root/$name" || return 1
      group "$@" "$name"
      [ $? = 0 ] || return 1
    fi
  done
}

fail=0; n=0; pids=()
for slot in 1 2 3 4 5 6; do
  worker "$@" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid" || fail=1; done

for name in $serial; do
  mkdir "$root/$name" && group "$@" "$name"
  [ $? = 0 ] || fail=1
done
for name in $groups $serial; do
  if [ -s "$root/$name.result" ] && read -r count status < "$root/$name.result" && [ "$count" -gt 0 ]; then
    n=$((n+count))
    [ -z "${CX_TEST_GROUPS:-}" ] || echo "$name: $count checks, fail=$status"
    [ "$status" = 0 ] || fail=1
  else
    echo "FAIL: $name did not finish"
    fail=1
  fi
done
rm -rf "$root"
echo "$2 ${3:-timeout}: $n checks, fail=$fail"; exit $fail
