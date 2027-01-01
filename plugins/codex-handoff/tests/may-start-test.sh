#!/usr/bin/env bash
# Run: bash tests/may-start-test.sh [unix|cmd]. Only the fake Codex can be used.
set -e
CX=$(cd "$(dirname "$0")/.." && pwd)/skills/codex-handoff/cx.sh
unset CODEX_HOME CODEX_HANDOFF_HOME CODEX_HANDOFF_WORKTREES CX_MODEL CX_EFFORT CX_ROUNDS CX_EXTRA_ROUND CX_LOW_OK CX_UNTIL
unset FAKE BURN
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home with space" CX_CLAUDE=none
export PATH="$T/bin:$(dirname "$(command -v git)"):/usr/bin:/bin:/c/Windows/System32"
H="$HOME/codex-handoff"; R="$H/runs/task"; W="$H/worktrees/task"
mkdir -p "$T/bin" "$R" "$T/main home/sessions" "$T/backup home/sessions"
here() { pwd -W 2>/dev/null || pwd -P; }
export CODEX_HOME=$(cd "$T/main home" && here) BK=$(cd "$T/backup home" && here)
export A="$HOME/calls" F="$CODEX_HOME/sessions/rollout-main.jsonl"
cd "$T"
cat > bin/fake <<'FAKE'
#!/usr/bin/env bash
acct=main; [ "$CODEX_HOME" != "$BK" ] || acct=backup
echo "$1 $acct $CODEX_HOME" >> "$A"
case "$1" in
  login)
    if [ "$FAKE" = signed-out ]; then echo "Not logged in" >&2; exit 1; fi
    [ "$FAKE" != slow-login ] || sleep 40
    echo "Logged in using ChatGPT" >&2; exit 0 ;;
  exec)
    echo '{"type":"thread.started","thread_id":"builder"}'
    if [ "$FAKE" = hit ]; then echo '{"type":"turn.failed","error":{"message":"You hit your spend cap today."}}'; exit 1; fi
    [ -z "$BURN" ] || echo "$BURN" >> "$F"
    while [ $# -gt 0 ]; do [ "$1" != -o ] || echo answer > "$2"; shift; done
    echo '{"type":"turn.completed"}'; exit 0 ;;
  app-server) case "$FAKE" in old|signed-out) exit 2 ;; esac ;;
  *) exit 2 ;;
esac
read -r init || exit 1
case "$init" in *'"id":1'*'"method":"initialize"'*'"name":"codex-handoff"'*'"title":"codex-handoff"'*'"version":'*) ;; *) exit 1 ;; esac
echo 'private warning' >&2
echo '{"method":"notice"}'
echo '{"id":1,"result":{}}'
read -r ready && read -r ask || exit 1
[ "$ready" = '{"method":"initialized"}' ] && [ "$ask" = '{"id":2,"method":"account/rateLimits/read"}' ] || exit 1
echo '{"id":123,"error":{"code":-32600}}'
echo '{"method":"account/rateLimits/updated","params":{}}'
case "$FAKE" in
  out) [ "$acct" != main ] || { echo '{"id":2,"error":{"code":-32600,"message":"private"}}'; exit; } ;;
  error) echo '{"error":{"code":-1},"id":2}'; exit ;;
  broken) echo '{"id":2,"result":'; exit ;;
  child)
    sleep 7 </dev/null >/dev/null 2>&1 &
    echo $! > "$HOME/child" ;;
  never|late)
    trap '' TERM
    echo "$$" > "$HOME/pids"
    sleep 50 &
    echo $! >> "$HOME/pids"
    wait
    [ "$FAKE" = late ] || exit ;;
  stop) echo saved > "$HOME/codex-handoff/codex-stopped.md" ;;
esac
[ "$acct" = main ] || DATA=$SECOND
printf '{"id":2,"res'
[ "$FAKE" != pieces ] || sleep 0.2
printf 'ult":%s}\n' "$DATA"
cat >/dev/null  # the client must close its end after the answer
FAKE
if [ "${1:-unix}" = cmd ]; then
  printf '%s\r\n' '@echo off' 'bash "%~dp0fake" %*' > bin/codex.cmd
else cp bin/fake bin/codex; chmod +x bin/codex; fi

now=$(date +%s); due=$((now + 500000)); soon=$((now + 15000)); past=$((now - 3600))
win() { echo "{\"usedPercent\":$1,\"windowDurationMins\":${2:-10080},\"resetsAt\":${3:-$due}}"; }
bucket() { echo "{\"primary\":$1,\"secondary\":${2:-null},\"rateLimitReachedType\":null,\"spendControlReached\":false}"; }
live() { export DATA="{\"rateLimits\":$(bucket "$@")}"; }
rec() { echo "{\"timestamp\":\"2026-12-18T${3:-10}:00:00Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"primary\":{\"used_percent\":$1,\"window_minutes\":10080,\"resets_at\":$2}${4:-}}}}"; }
set +e; n=0; fail=0
# A stopped process counts as gone, also while the system has yet to clear its entry (Z). Windows has no ps -o.
# Behind codex.cmd the pretend server is out of reach of a group kill, so that is not tested there. The real server
# ends by itself when its input closes, and that happens in every case.
kind=${1:-unix}
alive() {
  local i
  [ "$kind" != cmd ] || return 1
  for i in 1 2 3 4 5; do
    kill -0 "$1" 2>/dev/null || return 1
    case "$(ps -o stat= -p "$1" 2>/dev/null)" in Z*) return 1 ;; esac
    sleep 0.2
  done
}
bad() { echo "FAIL: $* -> $rc $out"; fail=1; }
is() { n=$((n+1)); local why=$1; shift; "$@" || bad "$why"; }
run() {
  local want=$1 part=$2; shift 2
  # Preserve trailing blank lines so a second line cannot disappear in $(...).
  out=$(bash "$CX" "$@" 2>&1; rc=$?; printf .; exit "$rc"); rc=$?; n=$((n+1))
  out=${out%.}; out=${out%$'\n'}
  [ "$rc" = "$want" ] && [[ "$out" = *"$part"* ]] || bad "$* expected $want $part"
  if [ "$1" = may-start ] && [ "$want" != 2 ]; then
    [[ "$out" = "$part"* && "$out" != *$'\n'* ]] || bad "not one decision line"
  fi
}
yes_at() { run 0 "yes: $1 ($2)" may-start "${3:-70}"; }
no() { run 1 "no: $1: ${2:-main} (${3:-live})" may-start "${4:-70}"; }
has() { is "$1" grep -qF -- "$1" <<< "$out"; }
run 2 usage may-start
run 2 usage may-start 1 2
for p in '' 0 -1 86 200 0.5 7a ' 2'; do run 2 '1 to 85' may-start "$p"; done
# Hide even installations in the extra search paths cx.sh adds.
echo 'command() { case "$2" in codex*) return 1 ;; esac; builtin command "$@"; }' > missing
BASH_ENV="$T/missing" run 2 'Codex is not installed' may-start 70
CX_LOW_OK=task CX_UNTIL=70 run 2 'CX_LOW_OK' read "$R" a "$R"
CX_UNTIL= run 2 '1 to 85' read "$R" a "$R"
CX_UNTIL=90 run 2 '1 to 85' build "$R" b "$W"
CX_UNTIL=70 run 2 'missing or empty' read "$R" a "$R"
is 'bad calls never reached Codex' test ! -s "$A"

rec 92 "$past" > "$F"; live "$(win 3)"
FAKE=pieces yes_at main live; has 'week 3%'; has 'UTC'
rec 88 "$soon" > "$F"; live "$(win 0)"; yes_at main live; has '0%'; yes_at main live 1
live "$(win 69.5)"; no used; has '70%'; denied=$out
live "$(win 84 300 "$soon")" "$(win 69 8640)"; yes_at main live
has '5 hours 84% resets'; has '8640 minutes 69% resets'
live "$(win 84.1 300 "$soon")" "$(win 0)"; no used; has '85%'
live "$(win 84)"; yes_at main live 85
live "$(win 85)"; no used main live 85
live "$(win 5 8639)"; no unknown
live "$(win 42 10080 null)"; no unknown; has '42% resets unknown'
live "$(win 0 300)"; no unknown
live "$(win 2)" "$(win 1 300 "$past")"; no unknown
for w in "$(win null)" "$(win 5 null)" "$(win -1)" "$(win 101)" "$(win '"4"')" '{}'; do
  live "$(win 1)" "$w"; no unknown
done
b=$(bucket "$(win 2)"); other=$(bucket "$(win 99)")
export DATA="{\"rateLimits\":$b,\"rateLimitsByLimitId\":{\"codex\":$b,\"other\":$other},\"ordinaryUsageAllowed\":true,\"accountId\":\"private\"}"
yes_at main live; has '2%'; is 'no identifier' test "${out%private*}" = "$out"
is 'no other bucket' test "${out%99%*}" = "$out"
DATA="{\"rateLimits\":$other,\"rateLimitsByLimitId\":{\"codex\":$b}}" no unknown
DATA="{\"rateLimitsByLimitId\":{\"other\":$b}}" no unknown
DATA="{\"rateLimitsByLimitId\":{\"codex\":$b}}" yes_at main live
DATA="{\"rateLimits\":$b,\"ordinaryUsageAllowed\":false}" no limit
DATA="{\"rateLimits\":$b,\"ordinaryUsageAllowed\":null}" yes_at main live; DATA="{\"rateLimits\":$b,\"ordinaryUsageAllowed\":0}" no unknown
DATA="{\"rateLimits\":$b,\"rateLimitsByLimitId\":{\"other\":{\"spendControlReached\":true}}}" no limit
DATA="{\"rateLimits\":{\"rateLimitReachedType\":\"rate_limit_reached\"}}" no limit
live "$(win 0)"
echo saved > "$H/codex-stopped.md"; no stopped main 'session files'
is 'saved stop intact' test "$(cat "$H/codex-stopped.md")" = saved
rm "$H/codex-stopped.md"
is 'no models started' test "$(grep -c '^exec ' "$A")" = 0
is 'no week records or warnings' test -z "$(find "$H" -type f)"
is 'session unchanged' test "$(cat "$F")" = "$(rec 88 "$soon")"

# Keep ordinary calls away from the live server. A refusal leaves even the prompt unclaimed.
for name in a b f c d e g h i j k; do printf 'brief\nAnswer each: none\n' > "$R/$name-brief.md"; done
: > "$A"
run 0 '88% used' limits
run 0 'plans' plans
run 0 main account
run 0 '' panel
run 0 'not stopped' resume
run 2 '85% or more' read "$R" a "$R"
is 'old calls used no server' test ! -s "$A"
live "$(win 69.5)"
CX_UNTIL=70 run 5 "$denied" read "$R" a "$R"
is 'identical refusal' test "$out" = "$denied"
is 'refused name free' test ! -e "$R/a-run.txt"
live "$(win 0)"
CX_UNTIL=70 run 0 'finished=yes' read "$R" a "$R"
is 'log still uses the session record' grep -q ',88%,88%,' "$H/runs-log.csv"
is 'one real start' test "$(grep -c '^exec main ' "$A")" = 1
is 'explicit main home' grep -qF "app-server main $CODEX_HOME" "$A"
# A private repository, as in cx-test.sh, for the linked worktree checks.
set -e
git init -q repo
git -C repo config core.autocrlf false
git -C repo -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
git -C repo worktree add -q "$W" -b cx/task
set +e
live "$(win 70)"; CX_UNTIL=70 run 5 'no: used:' build "$R" b "$W"
live "$(win 0)"; CX_UNTIL=70 run 0 'finished=yes' build "$R" b "$W"
live "$(win 85 300)" "$(win 3)"; CX_UNTIL=70 run 5 'no: used:' fix "$R" f "$W" builder
live "$(win 2)"; CX_UNTIL=70 run 0 'finished=yes' fix "$R" f "$W" builder
is 'each start checked' test "$(grep -c '^app-server ' "$A")" = 6

# A transport failure can use the newest record. A valid but incomplete reply cannot.
rec 9 "$due" 11 >> "$F"; rec 99 "$due" 09 >> "$F"
for problem in old error broken; do FAKE=$problem yes_at main 'session files'; has '9%'; done
live "$(win 3 300)"; no unknown
FAKE=out no sign-in
rec 69.5 "$due" > "$F"; FAKE=old no used main 'session files'
rec 1 null > "$F"; FAKE=old no unknown main 'session files'
rec 0 "$past" > "$F"; FAKE=old no unknown main 'session files'
rec 1 "$due" 10 ',"ordinary_usage_allowed":false' > "$F"; FAKE=old no limit main 'session files'
rec 1 "$due" 10 ',"secondary":{"window_minutes":300,"used_percent":85,"resets_at":'$soon'}' > "$F"
FAKE=old no used main 'session files'
rm "$F"; FAKE=old no unknown main 'session files'

for name in signed slow denied unchanged; do printf 'brief\nAnswer each: none\n' > "$R/$name-brief.md"; done
# Equal timestamps must agree on both windows. An identical duplicate is harmless.
live "$(win 4)"
named=$(rec 71 "$due" 10 ',"limit_id":"codex","secondary":{"window_minutes":300,"used_percent":4,"resets_at":'$soon'}')
unnamed=$(rec 2 "$due" 10 ',"secondary":{"window_minutes":300,"used_percent":84,"resets_at":'$soon'}')
printf '%s\n' "$named" "$unnamed" > "$F"; FAKE=old no unknown main 'session files'
printf '%s\n' "$unnamed" "$named" > "$F"; FAKE=old no unknown main 'session files'
printf '%s\n' "$unnamed" "$unnamed" > "$F"; FAKE=old yes_at main 'session files'

nulls=$DATA; DATA="${nulls/false/null}" yes_at main live; DATA="${nulls/false/0}" no unknown
rec 4 "$due" 10 ',"spend_control_reached":null' > "$F"; FAKE=old yes_at main 'session files'
# A newer record of another bucket that can't be read may hide a stop, so the older good one is not enough.
{ rec 4 "$due"; rec 4 "$due" 11 ',"limit_id":"other","ordinary_usage_allowed":0'; } > "$F"; FAKE=old no unknown main 'session files'
{ rec 4 "$due"; rec 4 "$due" 11 ',"limit_id":"other"'; } > "$F"; FAKE=old yes_at main 'session files'
b=$(bucket "$(win 4)")
with_id="{\"accountId\":\"one\",${b#\{}"
DATA="{\"rateLimits\":$with_id,\"rateLimitsByLimitId\":{\"codex\":${with_id/one/two}}}" no unknown
DATA="{\"accountId\":\"two\",\"rateLimits\":$with_id}" no unknown
DATA="{\"accountId\":\"one\",\"rateLimits\":$with_id}" yes_at main live

rec 5 "$due" > "$F"
FAKE=signed-out no sign-in; has 'Codex is not signed in'
FAKE=signed-out CX_UNTIL=70 run 5 'no: sign-in: main' read "$R" signed "$R"
FAKE=child yes_at main live
is 'child started' test -s "$HOME/child"
if alive "$(cat "$HOME/child")"; then bad 'server child survived normal exit'; fi

# Capture unreadable input and a missing parser with the raw line check above.
# What zstd says about a damaged file must not reach the answer.
printf '#!/bin/sh\necho "zstd: unsupported format" >&2; exit 1\n' > bin/zstd; chmod +x bin/zstd
rm "$F"; echo invalid > "$F.zst"
FAKE=old no unknown main 'session files'
rm "$F.zst"
echo 'perl() { case "$1" in -MJSON::PP) return 1 ;; esac; command perl "$@"; }' > no-parser
BASH_ENV="$T/no-parser" FAKE=old no unknown main 'session files'
rec 5 "$due" > "$F"
start=$SECONDS
FAKE=slow-login CX_UNTIL=70 run 5 'no: sign-in: main' read "$R" slow "$R"
is 'sign-in within 25 seconds' test "$((SECONDS - start))" -le 25
is 'failed sign-in never launched a model' test ! -e "$R/slow-run.txt"

# A denial newly written during the run stops later runs, even after successful work.
BURN="$(rec 6 "$due" 11 ',"ordinary_usage_allowed":false')" CX_UNTIL=70 run 0 'CODEX IS STOPPED' read "$R" denied "$R"
is 'new prohibition saved the stop' test -s "$H/codex-stopped.md"
rm -f "$H/codex-stopped.md"
CX_UNTIL=70 run 0 'finished=yes' read "$R" unchanged "$R"
is 'unchanged older denial did not stop the new week' test ! -e "$H/codex-stopped.md"

rec 10 "$due" > "$F"; rec 4 "$due" > "$BK/sessions/rollout-b.jsonl"
printf 'codex_backup: %s\n' "$BK" > "$H/plans.md"
export SECOND="{\"rateLimits\":$(bucket "$(win 7)")}"
live "$(win 85)"; no used
CX_UNTIL=70 run 5 'no: used: main' read "$R" c "$R"
FAKE=out no sign-in
FAKE=out CX_UNTIL=70 run 5 'no: sign-in: main' read "$R" c "$R"
echo backup > "$H/codex-account.txt"
FAKE=out yes_at backup live; has '7%'
FAKE=old yes_at backup 'session files'; has '4%'
rm "$H/codex-account.txt"
rec 100 "$due" > "$F"; yes_at backup live
CX_UNTIL=70 run 0 'account=backup' read "$R" c "$R"
is 'same backup for the run' grep -qF "exec backup $BK" "$A"

rec 10 "$due" > "$F"; live "$(win 0)"; : > "$A"
FAKE=stop CX_UNTIL=70 run 3 'no: stopped:' read "$R" d "$R"
CX_UNTIL=70 run 3 'CODEX IS STOPPED' read "$R" d "$R"
is 'no start while stopped' test ! -e "$R/d-run.txt"
rm "$H/codex-stopped.md"
FAKE=hit CX_UNTIL=70 run 3 'CODEX IS STOPPED' read "$R" d "$R"
is 'only one attempt' test "$(grep -c '^exec ' "$A")" = 1
is 'saved stop' test -s "$H/codex-stopped.md"
rm "$H/codex-stopped.md" "$H/codex-out-main.txt"
BURN="$(rec 100 "$due" 11)" CX_UNTIL=70 run 0 'CODEX IS STOPPED' read "$R" e "$R"
is 'finished and stopped' test -s "$H/codex-stopped.md"
rm "$H/codex-stopped.md" "$H/codex-out-main.txt"
rec 10 "$due" > "$F"; mkdir "$H/codex-resumed.txt"
BURN="$(rec 100 "$due" 11)" CX_UNTIL=70 run 3 'stop could not be saved' read "$R" g "$R"
is 'no carry-on' test "$(grep -c '^exec ' "$A")" = 3

# A hung server and its child ignore TERM. Exercise both timeout implementations.
rm "$H/plans.md" "$H/codex-stopped.md"; rec 91 "$due" > "$F"
for problem in never late; do
  if [ "$problem" = late ]; then printf '#!/bin/sh\nexit 1\n' > bin/timeout; chmod +x bin/timeout; fi
  start=$SECONDS; FAKE=$problem no used main 'session files'
  is "$problem within 35 seconds" test "$((SECONDS - start))" -le 35
  is "$problem really ran" test -s "$HOME/pids"
  while read -r pid; do n=$((n+1)); if alive "$pid"; then bad "$problem left process $pid"; fi; done < "$HOME/pids"
  rm "$HOME/pids"
done
echo "may-start: $n checks, fail=$fail"; exit "$fail"
