#!/usr/bin/env bash
# Tests cx.sh with a fake Codex in a throwaway home, so nothing is sent anywhere.
# Run: bash tests/cx-test.sh [unix|cmd] [perl]   (cmd: a Windows codex.cmd; perl: pretend there is no timeout command)
set -- "$(cd "$(dirname "$0")/.." && pwd)/skills/codex-handoff/cx.sh" "${1:-unix}" "${2:-}"
set -e; unset CODEX_HOME; CX=$1; T=$(mktemp -d); gitdir=$(dirname "$(command -v git)"); export HOME="$T/home with space"; H="$HOME/codex-handoff"; R="$H/runs/self"; W="$H/worktrees/self"; W2=$W-b
mkdir -p "$T/bin" "$T/plain" "$T/main" "$T/outside" "$R"
# Only system tools and the fake: the real Codex must never run from here.
export PATH="$T/bin:$gitdir:/usr/bin:/bin:/c/Windows/System32"; export A="$T/args" LOGIN="Logged in using ChatGPT"
[ "${3:-}" != perl ] || { printf '#!/bin/sh\nexit 1\n' > "$T/bin/timeout"; chmod +x "$T/bin/timeout"; }
if [ "$2" = unix ]; then cat > "$T/bin/codex" <<'F'
#!/bin/sh
echo "$* key=$CODEX_API_KEY" >> "$A"
[ "$1 $2" = "login status" ] && { echo "$LOGIN" >&2; [ "$LOGIN" != "Not logged in" ]; exit; }
[ "$1" = --version ] && exit
[ "$SID" = hang ] && { trap '' TERM; sleep 20; sleep 20; }
[ -n "$LIMITHIT" ] && { echo '{"type":"error","message":"You have hit your usage limit. Try again later."}'; exit 1; }
while [ $# -gt 0 ]; do [ "$1" = -o ] && [ -z "$NOANSWER" ] && echo answer > "$2"; shift; done
echo "{\"type\":\"thread.started\",\"thread_id\":\"$SID\"}"; echo '{"type":"turn.completed"}'
F
chmod +x "$T/bin/codex"
else printf '%s\r\n' '@echo off' 'echo %*>>"%~dp0..\args"' 'if "%1"=="login" (echo %LOGIN%& exit /b 0)' 'echo {"type":"thread.started","thread_id":"%SID%"}' 'echo {"type":"turn.completed"}' 'if "%NOANSWER%"=="" call :w %*' 'exit /b 0' ':w' 'if "%~1"=="" exit /b 0' 'if "%~1"=="-o" goto o' 'shift' 'goto w' ':o' 'echo answer>%2' > "$T/bin/codex.cmd"; fi
cd "$T/main"; git init -q .; git -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
git worktree add -q "$W" -b cx/self; git worktree add -q "$W2" -b cx/self-b; mkdir "$T/x"; git worktree add -q "$T/x/self" -b cx/elsewhere
for n in a b c d e f g h i j partial -x; do echo brief > "$R/$n-brief.md"; echo brief > "$T/outside/$n-brief.md"; done
set +e; fail=0; n=0
t() { want=$1; desc=$2; why=; shift 2; [ $want = ok ] || { why=$1; shift; }; out=$("$@" 2>&1); got=$?; n=$((n+1)); { [ $want = ok ] && [ $got = 0 ]; } || { [ $want = no ] && [ $got = 2 ] && grep -qF -- "$why" <<< "$out"; } || { echo "FAIL: $desc -> $got $out"; fail=1; }; }
has() { n=$((n+1)); tail -1 "$A" | grep -qF -- "$2" || { echo "FAIL: $1 -> $(tail -1 "$A")"; fail=1; }; }
export SID=builder; t ok "check" bash "$CX" check
LOGIN="Logged in using an API key" t no "check with an API key" "another way" bash "$CX" check
LOGIN="Logged in using an API key" t no "run with an API key" "another way" bash "$CX" read "$R" a "$R"
[ "$2" = cmd ] || LOGIN="Not logged in" t no "check when signed out" "is not signed in" bash "$CX" check
printf '#!/bin/sh\nexit 1\n' > "$T/bin/git"; chmod +x "$T/bin/git"; t no "check with a git that does not work" "Git is not installed" bash "$CX" check; rm "$T/bin/git"; hash -r
t ok "build in linked worktree" bash "$CX" build "$R" a "$W"; has "build args" "exec -m gpt-6.3-astra -c model_reasoning_effort=high -c model_provider=openai -s workspace-write"
t no "name reused" "already used" bash "$CX" build "$R" a "$W"
echo 1 > "$R/partial-exit.txt"; t no "leftover exit file" "already used" bash "$CX" read "$R" partial "$R"
export SID=judge; t ok "read in worktree" env CODEX_API_KEY=x bash "$CX" read "$R" b "$W"; has "read args" "model_reasoning_effort=xhigh -c model_provider=openai --skip-git-repo-check -s read-only"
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
t no "fix without a session" "needs the build" bash "$CX" fix "$R" e "$W"
export SID=builder; t ok "fix resuming the builder" bash "$CX" fix "$R" f "$W" builder; has "fix args" "-s workspace-write resume builder"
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
if [ "$(uname)" = Linux ]; then mkdir -p "$HOME/CODEX-HANDOFF/runs/self"; echo brief > "$HOME/CODEX-HANDOFF/runs/self/g-brief.md"
  t no "folder that differs only in upper case" "must be under" bash "$CX" read "$HOME/CODEX-HANDOFF/runs/self" g "$R"; fi
mkdir -p "$W/self"; echo brief > "$R/p-brief.md"; t no "folder inside a worktree, not its root" "not a worktree root" bash "$CX" build "$R" p "$W/self"; rmdir "$W/self"
# CODEX_HANDOFF_HOME and CODEX_HANDOFF_WORKTREES move the folders
AH="$T/alt home"; mkdir -p "$AH/runs/self"; echo brief > "$AH/runs/self/k-brief.md"; echo brief > "$AH/runs/self/l-brief.md"
CODEX_HANDOFF_HOME=relative t no "relative CODEX_HANDOFF_HOME" "full paths" bash "$CX" check
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t ok "check with moved folders" bash "$CX" check
out=$(CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" bash "$CX" check 2>&1); n=$((n+1)); grep -qF "alt home" <<< "$out" || { echo "FAIL: check names the moved folder -> $out"; fail=1; }
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t ok "build in a moved worktrees folder" bash "$CX" build "$AH/runs/self" k "$T/x/self"
CODEX_HANDOFF_HOME="$AH" CODEX_HANDOFF_WORKTREES="$T/x" t no "build in the default worktrees folder once moved" "not under" bash "$CX" build "$AH/runs/self" l "$W"
case "$(uname)" in MINGW*|MSYS*)  # a Windows path, as setx would store it
  CODEX_HANDOFF_HOME="$(cygpath -w "$AH")" CODEX_HANDOFF_WORKTREES="$(cygpath -w "$T/x")" t ok "Windows-style paths" bash "$CX" read "$AH/runs/self" l "$T/x/self"
  # A home folder that is a junction to another drive or folder, as some users set up
  JT="$T/junction-target"; J="$T/junction"; mkdir -p "$JT/runs/jself" "$JT/worktrees"; echo brief > "$JT/runs/jself/m-brief.md"; echo brief > "$JT/runs/jself/m2-brief.md"
  cmd //c mklink //J "$(cygpath -w "$J")" "$(cygpath -w "$JT")" >/dev/null
  git -C "$T/main" worktree add -q "$J/worktrees/jself" -b cx/jself
  CODEX_HANDOFF_HOME="$J" t ok "build through a junctioned home" bash "$CX" build "$J/runs/jself" m "$J/worktrees/jself"
  CODEX_HANDOFF_HOME="$J" t ok "read through a junctioned home" bash "$CX" read "$J/runs/jself" m2 "$J/worktrees/jself"
  git -C "$T/main" worktree remove --force "$J/worktrees/jself"; cmd //c rmdir "$(cygpath -w "$J")"
  # The same with the junction pointing to another drive (on GitHub's runners, temp is on C: and RUNNER_TEMP on D:)
  if [ -n "${RUNNER_TEMP:-}" ] && [ "$(cygpath -m "$RUNNER_TEMP" | cut -c1)" != "$(cygpath -m "$T" | cut -c1)" ]; then
    JT="$(cygpath -u "$RUNNER_TEMP")/cx-junction-target"; rm -rf "$JT"; mkdir -p "$JT/runs/xself" "$JT/worktrees"; echo brief > "$JT/runs/xself/n-brief.md"; echo brief > "$JT/runs/xself/o-brief.md"
    cmd //c mklink //J "$(cygpath -w "$J")" "$(cygpath -w "$JT")" >/dev/null
    git -C "$T/main" worktree add -q "$J/worktrees/xself" -b cx/xself
    CODEX_HANDOFF_HOME="$J" t ok "build through a junction to another drive" bash "$CX" build "$J/runs/xself" n "$J/worktrees/xself"
    CODEX_HANDOFF_HOME="$J" t ok "read through a junction to another drive" bash "$CX" read "$J/runs/xself" o "$J/worktrees/xself"
    git -C "$T/main" worktree remove --force "$J/worktrees/xself"; cmd //c rmdir "$(cygpath -w "$J")"; rm -rf "$JT"
  else echo "note: no second drive, skipped the junction-to-another-drive test"; fi ;; esac
CODEX_HANDOFF_HOME="$AH" t no "run folder in the default home once moved" "must be under" bash "$CX" read "$R" j "$R"
# Usage limits: the reading, the steps, the run log, the round limits and a reached limit
lim() { desc=$1; want=$2; out=$(bash "$CX" limits 2>&1); n=$((n+1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: $desc -> $out"; fail=1; }; }
rec() { echo "{\"timestamp\":\"$1\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"limit_id\":\"${5:-codex}\",\"primary\":{\"used_percent\":$2.0,\"window_minutes\":10080,\"resets_at\":$3},\"secondary\":null,\"credits\":{\"has_credits\":${4:-false},\"unlimited\":false},\"plan_type\":\"plus\",\"rate_limit_reached_type\":${6:-null}}}}"; }
S="$HOME/.codex/sessions/2026/12/18"; now=$(date +%s); day=86400
lim "limits with no record" "usage is unknown"
mkdir -p "$S"; rec 2026-12-18T01:00:00Z 10 $((now + 6 * day)) > "$S/rollout-a.jsonl"
lim "on pace" "step 0"; lim "names the week" "week: 10% used, 14% of the time gone"
rec 2026-12-18T02:00:00Z 44 $((now + 6 * day)) >> "$S/rollout-a.jsonl"; lim "ahead of pace" "step 1"
rec 2026-12-18T03:00:00Z 99 $((now + 6 * day)) false premium > "$S/rollout-b.jsonl"; lim "another limit's record is ignored" "week: 44% used"
for b in q0 q1 q2 q3 q4 q5 review-1 review-2 review-3 review-4 review-5 review-6; do echo brief > "$R/$b-brief.md"; done
t ok "build with a usage record" bash "$CX" build "$R" q0 "$W"; n=$((n+1)); tail -1 "$H/runs-log.csv" | grep -qF ",q0,build,high,gpt-6.3-astra,0,0,yes,44%,44%,n/a,n/a,builder" || { echo "FAIL: run log -> $(cat "$H/runs-log.csv")"; fail=1; }
rec 2026-12-18T04:00:00Z 60 $((now + 6 * day)) >> "$S/rollout-a.jsonl"; lim "far ahead of pace" "step 2"
rec 2026-12-18T05:00:00Z 90 $((now + 6 * day)) true >> "$S/rollout-a.jsonl"; lim "nearly used up" "step 3"; lim "extra credits" "Extra credits are on"
rec 2026-12-18T06:00:00Z 90 $((now - 60)) >> "$S/rollout-a.jsonl"; lim "reset time passed" "Don't assume the window has reset"; lim "reset time passed, step" "step unknown"
rec 2026-12-18T07:00:00Z 100 $((now + day)) false codex '"primary"' >> "$S/rollout-a.jsonl"; lim "limit reached" "step 4"
t ok "second fix round" bash "$CX" fix "$R" q1 "$W" builder; t ok "third fix round" bash "$CX" fix "$R" q2 "$W" builder
t no "fourth fix round" "3 fix rounds already ran" bash "$CX" fix "$R" q3 "$W" builder
t ok "fourth fix round with the user's OK" env CX_EXTRA_ROUND=1 bash "$CX" fix "$R" q3 "$W" builder
for b in 1 2 3 4; do t ok "review $b" bash "$CX" read "$R" review-$b "$W"; done
t no "fifth review" "4 reviews already ran" bash "$CX" read "$R" review-5 "$W"
t ok "fifth review with the user's OK" env CX_EXTRA_ROUND=1 bash "$CX" read "$R" review-5 "$W"
if [ "$2" = unix ]; then LIMITHIT=1 bash "$CX" read "$R" q4 "$W" > "$T/out" 2>&1; x=$?; n=$((n+1))
  [ $x = 3 ] && grep -q "LIMIT REACHED" "$T/out" || { echo "FAIL: reached limit -> $x $(cat "$T/out")"; fail=1; }; fi
pl() { desc=$1; want=$2; out=$(bash "$CX" plans 2>&1); n=$((n+1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: $desc -> $out"; fail=1; }; }
pl "plans not saved" "plans not set"; pl "plan that Codex reports" "ChatGPT plan as: plus"
printf 'claude_plan: big\r\nchatgpt_plan: plus\r\ntighter: codex\r\nbudget: claude-first\r\nlead: Supervisor\r\n' > "$H/plans.md"; pl "saved plans" "tighter: codex"
out=$(bash "$CX" plans 2>&1); n=$((n+1)); grep -q "needs a line" <<< "$out" && { echo "FAIL: good plans refused -> $out"; fail=1; }
printf 'tighter: maybe\nbudget: Max quality\n' > "$H/plans.md"; pl "bad tighter" "needs a line 'tighter:'"; pl "missing lead" "needs a line 'lead:'"
out=$(bash "$CX" plans 2>&1); n=$((n+1)); grep -q "needs a line 'budget:'" <<< "$out" && { echo "FAIL: good budget refused -> $out"; fail=1; }
out=$(bash "$CX" check 2>&1); n=$((n+1)); grep -q "budget: Max quality" <<< "$out" || { echo "FAIL: check shows the plans -> $out"; fail=1; }
rm "$H/plans.md"
rm -r "$HOME/.codex/sessions"
if [ "$2" = unix ]; then sed 's/limit=1800/limit=2/' "$CX" > "$T/short.sh"; export SID=hang; s=$(date +%s); bash "$T/short.sh" read "$R" i "$R" >/dev/null; s=$(( $(date +%s)-s )); x=$(cat "$R/i-exit.txt"); n=$((n+1))
  { [ "$x" = 124 ] || [ "$x" = 137 ]; } && [ $s -lt 15 ] || { echo "FAIL: time limit: exit $x after ${s}s"; fail=1; }; fi
git worktree remove --force "$W"; git worktree remove --force "$W2"; cd /; rm -rf "$T"; echo "$2 ${3:-timeout}: $n checks, fail=$fail"; exit $fail
