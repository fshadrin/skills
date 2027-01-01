#!/usr/bin/env bash
# Tests dr.sh in a throwaway home with throwaway projects. Nothing of the user's own is read or written.
# Run: bash tests/dr-test.sh
DR="$(cd "$(dirname "$0")/.." && pwd)/skills/daily-review/dr.sh"
unset DAILY_REVIEW_HOME DAILY_REVIEW_PROJECT DAILY_REVIEW_MORE CODEX_HANDOFF_HOME CLAUDE_CONFIG_DIR
T=$(mktemp -d) && cd "$T" && T=$(pwd -P) || exit 1
trap 'cd / && rm -rf -- "$T"' EXIT
trap 'exit 1' HUP INT TERM
export HOME="$T/home with space"; H="$HOME/daily-review"
mkdir -p "$HOME" "$T/repo one" "$T/plain" "$T/other/plain" "$T/bin"
# No gh and no claude from the real system: the test must not reach the network or a real account.
gitdir=$(dirname "$(command -v git)"); export PATH="$T/bin:$gitdir:/usr/bin:/bin"
for tool in gh claude codex; do printf '#!/bin/sh\nexit 1\n' > "$T/bin/$tool"; chmod +x "$T/bin/$tool"; done
fail=0; n=0
t() { want=$1; desc=$2; why=$3; shift 3; out=$("$@" 2>&1); got=$?; n=$((n + 1))
  { [ "$want" = ok ] && [ "$got" = 0 ] || { [ "$want" = no ] && [ "$got" = 2 ]; }; } && grep -qF -- "$why" <<< "$out" || { echo "FAIL: $desc -> $got $out"; fail=1; }; }
is() { n=$((n + 1)); [ "$2" = "$3" ] || { echo "FAIL: $1 -> '$2', not '$3'"; fail=1; }; }
part() { awk -v h="## $1" 'index($0, h) == 1 { on = 1; next } /^## / { on = 0 } on' <<< "$out"; }

# The corrections name each timestamp so a missing line cannot cancel out an extra one.
mkdir -p "$T/times/app"
for stamp in 08:59:59.999Z 09:00:00Z 09:00:00.000Z 09:00:00.001Z 09:00:00.750Z 09:00:01Z; do
  printf '{"type":"user","cwd":"app","timestamp":"2025-01-01T%s","message":{"content":"no, %s"}}\n' "$stamp" "$stamp"
done > "$T/times/app/one.jsonl"
# A later nested timestamp gets this old line past the quick filter. Only the record's own time counts.
echo '{"type":"user","cwd":"app","timestamp":"2025-01-01T08:59:59.999Z","message":{"timestamp":"2025-01-01T09:00:01Z","content":"no, old"}}' >> "$T/times/app/one.jsonl"
corrections() { perl "${DR%/*}/sessions.pl" "$T/times" "2025-01-01T$1" "$T/metrics" app | sed -n 's/^- no, //p'; }
is "inclusive start at a whole second" "$(corrections 09:00:00Z)" "$(printf '%s\n' 09:00:00Z 09:00:00.000Z 09:00:00.001Z 09:00:00.750Z 09:00:01Z)"
is "inclusive start within a second" "$(corrections 09:00:00.001Z)" "$(printf '%s\n' 09:00:00.001Z 09:00:00.750Z 09:00:01Z)"

# The newest chat offered both plugins. Vary only the installed catalog entries.
mkdir -p "$T/off/app"
echo '{"cwd":"app","timestamp":"2025-01-01T09:00:00Z","attachment":{"type":"skill_listing","names":["alpha:run","beta:run"]}}' > "$T/off/app/one.jsonl"
check_plugins() {
  local out
  out=$(perl "${DR%/*}/tools.pl" "$T/off" "$HOME" "$T/installed" "$T/projects" "$T/names" "$T/managed")
  is "$1: already off" "$(part 'Already off')" "- $2"
  is "$1: still on" "$(part 'Too new to judge')" "- $3"
}
printf 'alpha\tfirst/alpha\toff\nbeta\tfirst/beta\toff\n' > "$T/installed"
check_plugins "all off" "plugin alpha, plugin beta" none
printf 'alpha\tfirst/alpha\toff\nbeta\tfirst/beta\ton\n' > "$T/installed"
check_plugins "one off beside one on" "plugin alpha" "plugin beta"
printf 'alpha\tsecond/alpha\ton\nbeta\tsecond/beta\toff\n' >> "$T/installed"
check_plugins "one catalog on in either order" none "plugin alpha, plugin beta"

# The two commits straddle midnight UTC. Both authors wrote before the review period.
mkdir "$T/clock" && cd "$T/clock" && git init -q . || exit 1
git config user.name t; git config user.email t@t; git config core.autocrlf false
GIT_AUTHOR_DATE='2000-12-30T23:45:00+0200' GIT_COMMITTER_DATE='2001-01-01T05:25:00+0530' git commit -q --allow-empty -m "before midnight" || exit 1
GIT_AUTHOR_DATE='2000-12-31T14:00:00-0800' GIT_COMMITTER_DATE='2001-01-01T09:05:00+0900' git commit -q --allow-empty -m "fix: after midnight" || exit 1
bash "$DR" init > /dev/null || exit 1
echo 978306600 > "$H/clock/last-review"  # 2000-12-31 23:50 UTC
expected="- $(git rev-parse --short HEAD) 01-01 00:05 fix: after midnight
- $(git rev-parse --short HEAD^) 12-31 23:55 before midnight"
for zone in UTC0 EST5; do
  out=$(TZ=$zone bash "$DR" collect)
  is "Git labels commit times in $zone" "$(grep '^## Git ' <<< "$out")" "## Git (commit times in UTC)"
  is "commit times and order in $zone" "$(grep 'midnight$' <<< "$out")" "$expected"
  is "commits and fixes in $zone" "$(cut -d, -f2,3 "$H/clock/metrics.new")" "2,1"
done

# A blocked report stays due. The default folder is absent, then a custom one is available.
blocked_report() {
  is "$1: one reason" "$(sed -n '/^## Unused tools$/,/^$/p' <<< "$out")" "## Unused tools
Cannot make the report on unused tools: $2."
  is "$1: no recommendation" "$(grep -F 'dr.sh tools' <<< "$out")" ""
  is "$1: report date unchanged" "$(cat "$H/_shared/tools-last" 2>/dev/null || echo never)" "${3:-never}"
}
blocked_report "missing folder" "no session records at $HOME/.claude/projects"
t no "tools still needs a folder" "no session records at $HOME/.claude/projects" bash "$DR" tools
export CLAUDE_CONFIG_DIR="$T/custom home"
mkdir -p "$CLAUDE_CONFIG_DIR/projects"
# Hide Perl from command -v as well as from calls, without hiding other programs in /usr/bin.
without_perl() {
  bash -c 'command() { [ "$*" != "-v perl" ] && builtin command "$@"; }
           perl() { return 127; }
           . "$0" "$@"' "$DR" "$@"
}
out=$(without_perl collect)
blocked_report "missing Perl" "Perl is not installed"
t no "tools still needs Perl" "Perl is needed to read the session records" without_perl tools
printf '#!/bin/sh\necho "[]"\n' > "$T/bin/claude"
t ok "report offered as soon as Perl is back with a custom folder" "it was never made). Run: dr.sh tools" bash "$DR" collect
printf '#!/bin/sh\nexit 1\n' > "$T/bin/claude"
unset CLAUDE_CONFIG_DIR

cd "$T/repo one" && git init -q . && git config user.name t && git config user.email t@t && git config core.autocrlf false  # a checkout must give back the same bytes, on Windows too
echo "rule one" > RULES.md; git add . && git commit -q -m "first"
R="$H/repo one"
t no "a command before set-up" "not set up yet" bash "$DR" collect
t ok "status before set-up" "is not set up" bash "$DR" status
t ok "set-up" "set up for 'repo one'" bash "$DR" init
t ok "set-up twice" "already set up" bash "$DR" init
is "nothing is written into the project by set-up" "$(git status --porcelain)" ""

echo two > a.txt; git add . && git commit -q -m "fix: a thing"
t ok "a note" "note recorded" bash "$DR" note "the user said: run the tests, before pushing"
t no "an empty note" "say what to record" bash "$DR" note
t ok "first collect" "First review here" bash "$DR" collect
out=$(bash "$DR" collect)
for want in "Commits: 2 on all local branches, 2 of them on the checked-out one." "Commits marked as a fix or a revert in their title: 1." "fix: a thing" "run the tests, before pushing" "First record of the tools" "git: git version"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $out"; fail=1; }; done
n=$((n + 1)); grep -q "## GitHub" <<< "$out" && { echo "FAIL: GitHub section without a GitHub remote"; fail=1; }
git remote add origin https://github.com/example/example.git
t ok "collect with gh failing" "gh could not list pull requests" bash "$DR" collect

# GitHub runs: list returns the selected columns, view returns the jobs as JSON.
cat > "$T/bin/gh" <<'GH'
#!/bin/sh
case "$1 $2" in
  "pr list") exit 0 ;;
  "run list")
    row() {
      if [ "$ids" = yes ]; then printf '2099-01-01T00:%s:00Z\t%s\t' "$1" "$2"; fi
      echo "$3"
    }
    case "$5 $6" in "--json "*databaseId*) ids=yes ;; *) ids=no ;; esac
    if [ "$DR_TEST_MIXED" = yes ]; then
      row 08 10 "failure Mixed on main"
      row 07 11 "failure Incomplete on main"
      row 06 12 "failure Empty on main"
      row 05 13 "failure Unreadable on main"
      row 04 14 "failure No evidence on main"
      exit 0
    fi
    if [ "$DR_TEST_MULTILINE" = yes ]; then
      row 08 31926489012 "failure Build
and test on main"
      exit 0
    fi
    row 09 90 "success Build on main"
    [ "$DR_TEST_CANCELLED" != yes ] || { row 08 91 "cancelled Build on main"; exit 0; }
    [ "$DR_TEST_GREEN" != yes ] || exit 0
    row 08 81 "failure Build and test on fix/one"
    row 01 99 "failure Build on main"
    row 07 72 "failure Build on main"
    row 06 45 "failure Build on main"
    row 05 54 "failure Build on main"
    row 04 63 "failure Build on main" ;;
  "run view")
    echo "$*" >> "$HOME/views"
    case "$3" in
      10) echo '{"jobs":[{"name":"Mac","conclusion":"cancelled"},{"name":"Test","conclusion":"failure","steps":[{"name":"Checks","conclusion":"failure"}]}]}' ;;
      11) echo '{"jobs":[{"name":"Linux","conclusion":"cancelled"},{"name":"Windows"}]}' ;;
      12) echo '{"jobs":[]}' ;;
      13) echo 'invalid JSON' ;;
      14) echo '{"jobs":[{"name":"Test","conclusion":"success"}]}' ;;
      81|31926489012) echo '{"jobs":[{"name":"Linux tests","conclusion":"failure","steps":[{"name":"Setup","conclusion":"success"},{"name":"Run checks","conclusion":"failure"}]}]}' ;;
      72) exit 1 ;;
      45) exit 124 ;; # timeout
      54) echo '{"jobs":[{"name":"Lint","conclusion":"failure","steps":[{"name":"Style","conclusion":"failure"},{"name":"Types","conclusion":"failure"}]},{"name":"Windows","conclusion":"failure","steps":[]},{"name":"Docs","conclusion":"success"}]}' ;;
      63) echo '{"jobs":[{"name":"Mac","conclusion":"cancelled","steps":[]}]}' ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
GH
export DAILY_REVIEW_PROJECT=ci
bash "$DR" init > /dev/null
: > "$HOME/views"
out=$(bash "$DR" collect)
is "failed run names the failed job and step" "$(grep -F 'Linux tests' <<< "$out")" "  - Linux tests failed: Run checks"
is "CI summary and newest five reported failures" "$(sed -n '/^CI runs:/,/^$/p' <<< "$out")" "CI runs: 7, confirmed failures: 2, cancelled only: 1, not established: 3.
Runs GitHub marked as failures before checking jobs:
- 1 failure Build and test on fix/one
- 5 failure Build on main
- Build and test on fix/one (run 81)
  - Linux tests failed: Run checks
- Build on main (run 72)
  - Could not read job details.
- Build on main (run 45)
  - Reading job details timed out.
- Build on main (run 54)
  - Lint failed: Style, Types
  - Windows failed (no failed step reported)
- Build on main (run 63)
  - Mac cancelled"
is "all runs still count in metrics" "$(cut -d, -f4,5,10,11 "$H/ci/metrics.new")" "7,2,1,3"
is "only five views, jobs only, newest first" "$(cat "$HOME/views")" "$(printf 'run view %s --json jobs\n' 81 72 45 54 63)"
t ok "record the CI counts" "recorded" bash "$DR" record 0 none
is "record keeps the split" "$(cut -d, -f4,5,10,11 "$H/ci/metrics.csv")" "7,2,1,3"
t ok "weekly CI counts" "CI runs: 7, confirmed failures: 2 (28%), cancelled only: 1, not established: 3" bash "$DR" weekly
# The fifth field in older records counted failures reported by GitHub.
earlier=$(perl -MPOSIX -e 'print strftime "%Y-%m-%d", gmtime(time - 10*86400)')
printf '%s,8,2,5,4,10,3,6,2\n%s,6,1,3,2,4,1,3,1\n' "$earlier" "$(date -u +%Y-%m-%d)" >> "$H/ci/metrics.csv"
out=$(bash "$DR" weekly)
is "old CI counts in a mixed week and an older week" "$(grep '^- CI runs:' <<< "$out")" "- CI runs: 10, confirmed failures: 2, cancelled only: 1, not established: 5 (2 from older records) (before: 5, confirmed failures: 0, cancelled only: 0, not established: 4 (4 from older records))"
is "other fields still line up" "$(grep '^- Failed tool calls' <<< "$out")" "- Failed tool calls in sessions: 25% (before: 30%)"
unset DAILY_REVIEW_PROJECT
: > "$HOME/views"
out=$(DR_TEST_MIXED=yes bash "$DR" collect)
is "a failed job wins over a cancellation, incomplete evidence stays unknown" "$(sed -n '/^CI runs:/,/^$/p' <<< "$out" | grep -E '^CI runs:|^  - ')" "CI runs: 5, confirmed failures: 1, cancelled only: 0, not established: 4.
  - Test failed: Checks
  - Linux cancelled
  - No failed or cancelled job reported.
  - Could not read job details.
  - No failed or cancelled job reported."
is "no retries on bad details" "$(cat "$HOME/views")" "$(printf 'run view %s --json jobs\n' 10 11 12 13 14)"
: > "$HOME/views"
out=$(DR_TEST_GREEN=yes bash "$DR" collect)
is "no failures" "$(sed -n '/^CI runs:/,/^$/p' <<< "$out")" "CI runs: 1, confirmed failures: 0, cancelled only: 0, not established: 0."
is "no view when nothing failed" "$(cat "$HOME/views")" ""
out=$(DR_TEST_CANCELLED=yes bash "$DR" collect)
is "a run that GitHub itself calls cancelled is counted" "$(grep '^CI runs:' <<< "$out")" "CI runs: 2, confirmed failures: 0, cancelled only: 1, not established: 0."
out=$(DR_TEST_MULTILINE=yes bash "$DR" collect)
is "a multiline workflow keeps its full name and branch" "$(sed -n '/^CI runs:/,/^$/p' <<< "$out")" "CI runs: 1, confirmed failures: 1, cancelled only: 0, not established: 0.
Runs GitHub marked as failures before checking jobs:
- 1 failure Build and test on main
- Build and test on main (run 31926489012)
  - Linux tests failed: Run checks"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/gh"

# Check positive and negative titles separately so a false positive cannot mask a miss.
mkdir "$T/titles" && cd "$T/titles" && git init -q . || exit 1
git config user.name t; git config user.email t@t; git config core.autocrlf false
bash "$DR" init > /dev/null
for title in 'fix: a thing' 'Fix(parser): crash' 'daily-review: fix the skill description' 'hotfix: crash' 'Revert "change"' \
             'ui: HOTFIX: crash' 'api: rEvErT change' 'fix: fix twice' 'Build Tools: fix caching'; do
  git commit -q --allow-empty -m "$title" || exit 1
done
out=$(bash "$DR" collect)
is "one count per marked title" "$(grep '^Commits marked' <<< "$out")" "Commits marked as a fix or a revert in their title: 9."
is "all positive titles including multi-word parts" "$(cut -d, -f2,3 "$H/titles/metrics.new")" "9,9"
for title in 'fixture setup' 'prefix change' 'fewer repairs' 'Release only after the tests pass' 'ui: fixes' 'hotfixes' 'reverted' 'mention a fix' \
             'Build Tools: fixture setup'; do
  git commit -q --allow-empty -m "$title" || exit 1
done
bash "$DR" collect > /dev/null
bash "$DR" record 0 none > /dev/null
is "whole words only, same stored fields" "$(cut -d, -f2,3 "$H/titles/metrics.csv")" "18,9"
t ok "weekly marked titles" "Commits marked as a fix or a revert in their title: 50%" bash "$DR" weekly
cd "$T/repo one" || exit 1

# Claude Code's own session records: two sessions of this project, one of another, one line that is not JSON.
S="$HOME/.claude/projects/some-slug"; mkdir -p "$S" "$HOME/.claude/projects/other"; ts=$(date -u +%Y-%m-%dT%H:%M:%S.000Z); here=$(pwd -P)
case "$here" in /?/*) command -v cygpath > /dev/null 2>&1 && here=$(cygpath -m "$here") ;; esac   # as Windows writes it
use() { printf '{"type":"assistant","sessionId":"%s","cwd":"%s","timestamp":"%s","message":{"role":"assistant","model":"claude-test-1","content":[{"type":"tool_use","id":"%s","name":"Bash","input":{"command":"npm test --silent"}}]}}\n' "$1" "$2" "$ts" "$3"; }
res() { printf '{"type":"user","sessionId":"%s","cwd":"%s","timestamp":"%s","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"%s","content":"%s","is_error":%s}]}}\n' "$1" "$2" "$ts" "$3" "$4" "$5"; }
say() { printf '{"type":"user","sessionId":"%s","cwd":"%s","timestamp":"%s","message":{"role":"user","content":"%s"}}\n' "$1" "$2" "$ts" "$3"; }
{ use s1 "$here" a; res s1 "$here" a "Exit code 1\\nTypeError: x is not a function" true; use s1 "$here" b; res s1 "$here" b "Exit code 1\\nTypeError: again" true
  use s1 "$here" c; res s1 "$here" c "all good" false; say s1 "$here" "[Request interrupted by user]"; say s1 "$here" "use pnpm here, not npm"
  say s1 "$here" "<system-reminder>not typed</system-reminder>"; echo "not json"; say s1 "$here/sub" "thanks"
  say s1 "$here" "<wake><message from=\\\"human\\\" author=\\\"A\\\">no, relayed words</message><system-note>not typed either</system-note></wake>"
  printf '{"type":"user","sessionId":"s1","cwd":"%s","timestamp":"2020-01-01T00:00:00.000Z","message":{"role":"user","content":"no, long ago"}}\n' "$here"; } > "$S/one.jsonl"
# A large line of this project (a file that was read) keeps its place in the counts, and words inside it are not taken for a refusal.
# Large lines of this project (a file that was read). Each result here is an error of a tool of its own, so a line that
# is lost shows as a missing name: a cut inside a character, an escape or a surrogate pair makes a line unreadable.
big=$(printf 'x%.0s' $(seq 1 9000)); cyr=$(printf 'я%.0s' $(seq 1 3000)); esc=$(printf '\\\\ud83d%.0s' $(seq 1 1500)); many=$(printf 'a\\n\\"%.0s' $(seq 1 70000)); emo=$(printf '\\ud83d\\ude00%.0s' $(seq 1 1500))
long() { printf '{"type":"assistant","sessionId":"s1","cwd":"%s","timestamp":"%s","message":{"role":"assistant","content":[{"type":"tool_use","id":"%s1","name":"%s","input":{}},{"type":"tool_use","id":"%s2","name":"%s","input":{}}]}}\n' "$here" "$ts" "$1" "$1" "$1" "$1"; res s1 "$here" "${1}1" "$2" true; res s1 "$here" "${1}2" "$2" true; }
{ long Ascii "$big The user doesn't want to proceed with this tool use."; long Quoted "The log says: the edit was rejected. $big"
  long Many "$many"
  long Order "$big" | sed 's/^\(.*\)\("cwd":"[^"]*",\)\("timestamp":"[^"]*",\)/\1\3\2/'   # the time may stand before the folder
  for i in 1 2 3 4 5 6; do long "Esc$i" "${big:0:$i}$esc"; done; for i in 0 1; do long "Cyr$i" "${big:0:$i}$cyr"; long "Emo$i" "${big:0:$i}$emo"; done
  say s1 "$here" "<wake><system-note>$big</system-note><message from=\\\"human\\\" author=\\\"A\\\">no, a long correction $big</message></wake>"; } > "$HOME/long.jsonl"
{ use s2 "$here" d; res s2 "$here" d "The user doesn't want to proceed with this tool use." true; } > "$S/two.jsonl"
{ use s3 "$T/elsewhere" e; res s3 "$T/elsewhere" e "Exit code 9" true; say s3 "$T/elsewhere" "no, wrong project"; } > "$HOME/.claude/projects/other/three.jsonl"
out=$(bash "$DR" collect)
for want in "Claude models used: claude-test-1 (2 sessions)." "Sessions: 2. Messages typed by the user: 3. Tool calls: 4, failed: 2. Interrupted by the user: 1. Actions the user refused: 1." 'Bash `npm test`: 2 times. Last error: Exit code 1 TypeError: again' "- use pnpm here, not npm" "- no, relayed words"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $(sed -n '/Claude Code sessions/,/^## Git/p' <<< "$out")"; fail=1; }; done
for unwanted in "long ago" "wrong project" "not typed" "<wake>"; do n=$((n + 1)); ! grep -qF -- "$unwanted" <<< "$out" || { echo "FAIL: collect shows '$unwanted'"; fail=1; }; done
cp "$HOME/long.jsonl" "$S/long.jsonl"; out=$(bash "$DR" collect); rm "$S/long.jsonl" "$HOME/long.jsonl"
for want in "Messages typed by the user: 4. Tool calls: 32, failed: 30. Interrupted by the user: 1. Actions the user refused: 1." "- no, a long correction"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect over long lines lacks '$want' -> $(sed -n '/Claude Code sessions/,/^## Git/p' <<< "$out" | cut -c1-300)"; fail=1; }; done

t ok "an idea" "idea kept" bash "$DR" idea "Check the lock file in CI"
t ok "collect lists the idea" "1. $(date -u +%Y-%m-%d) Check the lock file in CI" bash "$DR" collect
t no "an idea number that is not there" "no idea number 2" bash "$DR" idea drop 2
t ok "take the idea off" "taken off" bash "$DR" idea drop 1
# Jobs AI could not finish: kept with the reason and the model, and marked once the model has changed.
sm() { printf '{"type":"assistant","message":{"model":"%s"}}\n' "$1" > "$S/model.jsonl"; touch "$S/model.jsonl"; for o in "$S"/[!m]*.jsonl "$HOME"/.claude/projects/other/*.jsonl; do touch -t "$(date +%Y%m%d)0000" "$o"; done; }
n=$((n + 1)); ! grep -q "could not finish" <<< "$(bash "$DR" collect)" || { echo "FAIL: an empty list of unfinished jobs is shown"; fail=1; }
t no "an unfinished job without a reason" "usage: dr.sh stuck" bash "$DR" stuck "Draw the map"
t no "an unfinished job with a wrong reason" "usage: dr.sh stuck" bash "$DR" stuck "Draw the map" hard "x"
t no "an unfinished job without what failed" "usage: dr.sh stuck" bash "$DR" stuck "Draw the map" model
rm -f "$R/stuck.md"; t no "taking off a job when there is no list yet" "no unfinished job number 1" bash "$DR" stuck drop 1
sm claude-old-1; t ok "an unfinished job, for the model" "kept, to try again" bash "$DR" stuck "Draw the map" model "roads cross the river; compare with the plan" claude-old-1
t no "a model name with a space" "name the model by its id" bash "$DR" stuck "x" model "x" "claude 5"
t ok "an unfinished job, for the check" "kept, to try again" bash "$DR" stuck "Make it feel fast" no-check "nobody could say when it was right"
t ok "an unfinished job, model not known" "kept, to try again" bash "$DR" stuck "Sort the list" model "wrong order"
t ok "an unfinished job, tried by another maker's model" "kept, to try again" bash "$DR" stuck "Tune the sound" model "too loud" gpt-9
out=$(bash "$DR" collect); today=$(date -u +%Y-%m-%d)
for want in "1. $today [model, claude-old-1] Draw the map. What failed: roads cross the river; compare with the plan" "2. $today [no-check, model unknown] Make it feel fast." "Newest Claude model used on this computer: claude-old-1."; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $out"; fail=1; }; done
n=$((n + 1)); ! grep -q "MODEL HAS CHANGED" <<< "$out" || { echo "FAIL: a job is marked although the model is the same"; fail=1; }
sm claude-new-2; out=$(bash "$DR" collect); is "only the job that failed for the model is marked" "$(grep "MODEL HAS CHANGED" <<< "$out" | cut -c1-2)" "1."
t no "a job number that is not there" "no unfinished job number 5" bash "$DR" stuck drop 5
t ok "take the first job off" "taken off" bash "$DR" stuck drop 1
is "the other job stays" "$(grep -c "Make it feel fast" "$R/stuck.md") $(grep -c . "$R/stuck.md")" "1 3"
rm "$S/model.jsonl"
t no "a wrong kind" "kind must be one of" bash "$DR" propose magic "x"
t no "a folder as target" "is a folder" bash "$DR" propose rule "x" .
t ok "stage a change" "staged" bash "$DR" propose rule "Run the tests, before pushing" RULES.md docs/new.md "$T/outside settings.json"
id=$(ls "$R/pending"); C="$R/pending/$id"
is "the title has no comma in the record" "$(tail -1 "$R/history.csv" | awk -F, '{print NF}')" 5
t no "a second change on one day" "One change a day" bash "$DR" propose rule "another"
t ok "pending lists it" "$id [rule]" bash "$DR" pending
t no "approve with the placeholder text" "placeholder text" bash "$DR" approve "$id"
sed -i.bak 's/^(the lesson behind it.*/Tests catch what reading misses./' "$C/change.md"
t no "approve with an untouched copy" "is the same as the file now" bash "$DR" approve "$id"
echo "rule two: run the tests before pushing" >> "$C/new/1"
t no "approve with an empty new file" "is empty" bash "$DR" approve "$id"
echo "new doc" > "$C/new/2"; echo '{"a":1}' > "$C/new/3"
is "staging changed nothing in the project" "$(git status --porcelain)" ""
t ok "diff shows the change" "+rule two" bash "$DR" diff "$id"
echo "edited meanwhile" >> RULES.md
t no "approve after the file changed" "changed since" bash "$DR" approve "$id"
n=$((n + 1)); [ ! -e docs/new.md ] && [ ! -e "$T/outside settings.json" ] || { echo "FAIL: a refused approve wrote a file"; fail=1; }
git checkout -q RULES.md
t ok "approve" "applied" bash "$DR" approve "$id"
is "the rule file" "$(tail -1 RULES.md)" "rule two: run the tests before pushing"
is "the new file" "$(cat docs/new.md)" "new doc"
is "the file outside the project" "$(cat "$T/outside settings.json")" '{"a":1}'
t no "approve twice" "no change $id in pending" bash "$DR" approve "$id"
t no "an id that climbs out" "is not a change id" bash "$DR" approve "../open/$id"
t ok "collect lists the open change" "$id [rule]" bash "$DR" collect
t no "close without evidence" "say what shows it" bash "$DR" close "$id" done
t ok "decision" "decision recorded" bash "$DR" decision "Keep the ledger outside the repository" "the repository is public"
t no "a decision without a reason" "what was decided and why" bash "$DR" decision "x"
out=$(bash "$DR" collect)
for want in "What the project is: MISSING" "Instructions for AI sessions: MISSING" "Decisions recorded: 1 in all" "Keep the ledger outside the repository. Why: the repository is public"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $out"; fail=1; }; done
echo readme > README.md; git add README.md; git commit -q -m "readme"; git commit -q --allow-empty -m "more work"
t ok "a document that lags" "README.md (last changed 0 days ago, 1 commits since)" bash "$DR" collect
t ok "lesson" "lesson recorded" bash "$DR" lesson "Tests before pushing"
t ok "record the review" "recorded" bash "$DR" record 1 "$id"
t no "record without numbers" "usage" bash "$DR" record x
t ok "collect after a review" "No change in tools" bash "$DR" collect
n=$((n + 1)); bash "$DR" collect | grep -q "First review here" && { echo "FAIL: a second review still says first"; fail=1; }
t ok "close as done" "closed as done" bash "$DR" close "$id" done "the rule is in RULES.md and the tests ran before the next push"
n=$((n + 1)); grep -qF "repo one: [rule] Run the tests, before pushing. Why: Tests catch what reading misses." "$H/_shared/proven.md" || { echo "FAIL: the proven change was not shared -> $(cat "$H/_shared/proven.md" 2>&1)"; fail=1; }
t ok "weekly trend" "Commits marked as a fix or a revert in their title: 25% (no earlier week yet)" bash "$DR" weekly
t ok "weekly trend of sessions" "Failed tool calls in sessions: 50%" bash "$DR" weekly
t ok "weekly" "Changes staged: 1. Approved: 1. Rejected: 0. Proven and closed: 1." bash "$DR" weekly
t ok "weekly counts the review" "Reviews: 1 (0 with no change proposed). Lessons kept: 1." bash "$DR" weekly
DAILY_REVIEW_MORE=1 t ok "a second change when asked for" "only marks it approved" env DAILY_REVIEW_MORE=1 bash "$DR" propose other "Update the tool"
id2=$(ls "$R/pending"); t ok "reject" "rejected" bash "$DR" reject "$id2" "not now"
t no "undo a rejected change" "never applied" bash "$DR" undo "$id2" "not applied"
is "the rejected change is kept" "$(ls "$R/rejected")" "$id2"

# Undo: the files go back, unless one was edited after the change was applied.
DAILY_REVIEW_MORE=1 bash "$DR" propose rule "A rule to take back" RULES.md extra.md > /dev/null; id3=$(ls "$R/pending"); C3="$R/pending/$id3"
sed -i.bak 's/^(the lesson behind it.*/Because./' "$C3/change.md"; echo "rule three" >> "$C3/new/1"; echo extra > "$C3/new/2"; before=$(cat RULES.md)
t ok "approve the change to take back" "applied" bash "$DR" approve "$id3"
echo "edited by hand" >> extra.md
t no "undo after a later edit" "changed after" bash "$DR" undo "$id3" "not wanted"
is "a refused undo restores nothing" "$(tail -1 RULES.md)" "rule three"
echo extra > extra.md
t no "undo without a reason" "say why" bash "$DR" undo "$id3"
t ok "undo" "taken back" bash "$DR" undo "$id3" "not wanted"
is "the file is as before" "$(cat RULES.md)" "$before"
n=$((n + 1)); [ ! -e extra.md ] || { echo "FAIL: undo left the new file"; fail=1; }
t ok "weekly counts the undo" "Taken back: 1." bash "$DR" weekly
t no "the shared folder's name as a project" "cannot be used" env DAILY_REVIEW_PROJECT=_shared bash "$DR" status

# A closed change keeps its saved files. Check every target before touching the first one.
echo original > existing.txt
t ok "stage a change to close" "staged" env DAILY_REVIEW_MORE=1 bash "$DR" propose rule "Close then undo" added.txt existing.txt
cid=$(ls "$R/pending"); pending="$R/pending/$cid"; closed="$R/closed/$cid"
sed -i.bak 's/^(the lesson behind it.*/Because./' "$pending/change.md"
echo added > "$pending/new/1"; echo applied > "$pending/new/2"
t no "undo before approval" "never applied" bash "$DR" undo "$cid" "too early"
t ok "apply before closing" "applied" bash "$DR" approve "$cid"
t ok "close before undo" "closed as done" bash "$DR" close "$cid" done "both files checked"
history=$(cat "$R/history.csv"); record=$(cat "$closed/change.md")
mv "$closed/change.md" "$T/saved"
t no "undo with a missing change record" "missing change.md" bash "$DR" undo "$cid" "missing record"
mv "$T/saved" "$closed/change.md"
echo edited > existing.txt
t no "undo after editing a closed change" "changed after" bash "$DR" undo "$cid" "too late"
# A final target without a newline still needs to be checked and restored.
targets=$(cat "$closed/targets"); printf '%s' "$targets" > "$closed/targets"
t no "undo checks the unterminated last target" "changed after" bash "$DR" undo "$cid" "too late"
is "the later edit survives" "$(cat existing.txt)" edited
echo applied > existing.txt
for copy in base/2 new/2 targets base/1.absent; do
  mv "$closed/$copy" "$T/saved"
  t no "undo without $copy" "no saved copy" bash "$DR" undo "$cid" "missing copy"
  mv "$T/saved" "$closed/$copy"
done
is "refusals leave the first file" "$(cat added.txt)" added
is "a missing original never means delete" "$(cat existing.txt)" applied
is "refusals leave the record" "$(cat "$closed/change.md")" "$record"
is "refusals leave history" "$(cat "$R/history.csv")" "$history"
t ok "undo after close as done" "taken back" bash "$DR" undo "$cid" "no longer needed"
is "closed undo restores the original" "$(cat existing.txt)" original
n=$((n + 1)); [ ! -e added.txt ] || { echo "FAIL: closed undo left the added file"; fail=1; }
t no "undo twice" "already undone" bash "$DR" undo "$cid" "again"
is "one undo in the closed record" "$(grep -c '^undone:' "$closed/change.md")" 1
is "one undo in history" "$(grep -c ",undone,$cid," "$R/history.csv")" 1

# Example text in the proposal is not an undo by the script.
for state in open closed; do
  echo original > example.txt
  t ok "stage an example ($state)" "staged" env DAILY_REVIEW_MORE=1 bash "$DR" propose rule "Example" example.txt
  cid=$(ls "$R/pending"); pending="$R/pending/$cid"
  sed -i.bak 's/^(the lesson behind it.*/Because./' "$pending/change.md"
  printf '\n```\nundone: show original version\n```\n' >> "$pending/change.md"
  echo applied > "$pending/new/1"
  t ok "approve the example ($state)" "applied" bash "$DR" approve "$cid"
  if [ "$state" = closed ]; then t ok "close the example" "closed as done" bash "$DR" close "$cid" done "checked"; fi
  t ok "undo ignores example text ($state)" "taken back" bash "$DR" undo "$cid" "restore original"
  is "example file restored ($state)" "$(cat example.txt)" original
done

# A change without files, and one that was offered to other projects, can be taken back too.
DAILY_REVIEW_MORE=1 bash "$DR" propose other "Set something by hand" > /dev/null; idm=$(ls "$R/pending"); sed -i.bak 's/^(the lesson behind it.*/Because C:\\new./' "$R/pending/$idm/change.md"
bash "$DR" approve "$idm" > /dev/null; bash "$DR" close "$idm" done "seen" > /dev/null
n=$((n + 1)); grep -qF "Set something by hand. Why: Because" "$H/_shared/proven.md" || { echo "FAIL: the change made by hand was not shared"; fail=1; }
others=$(grep -vF "Set something by hand" "$H/_shared/proven.md")
t ok "undo of a change without files" "take back by hand" bash "$DR" undo "$idm" "not wanted"
is "only the undone change is no longer shared" "$(cat "$H/_shared/proven.md")" "$others"
DAILY_REVIEW_MORE=1 bash "$DR" propose rule "An emptied list" RULES.md > /dev/null; ide=$(ls "$R/pending"); sed -i.bak 's/^(the lesson behind it.*/Because./' "$R/pending/$ide/change.md"; echo x >> "$R/pending/$ide/new/1"
bash "$DR" approve "$ide" > /dev/null; cp "$R/open/$ide/targets" "$T/list"; : > "$R/open/$ide/targets"
t no "undo with an emptied list of files" "no saved copy" bash "$DR" undo "$ide" "not wanted"
cp "$T/list" "$R/open/$ide/targets"; t ok "undo once the list is back" "taken back" bash "$DR" undo "$ide" "not wanted"

# A folder without Git, and a second folder with the same name.
cd "$T/plain"; echo x > notes.txt
t ok "set-up without Git" "no Git" bash "$DR" init
t ok "another project sees what was proven" "repo one: [rule] Run the tests" bash "$DR" collect
t ok "collect says there is no Git" "NO GIT" bash "$DR" collect
t ok "collect without Git" "notes.txt" bash "$DR" collect
bash "$DR" record 0 none > /dev/null; sleep 1; echo y > later.txt
out=$(bash "$DR" collect); n=$((n + 1)); grep -q "later.txt" <<< "$out" && ! grep -q "notes.txt" <<< "$out" || { echo "FAIL: only files changed since the last review -> $out"; fail=1; }
cd "$T/other/plain"
t no "another folder with the same name" "Two projects share the folder name" bash "$DR" collect
t ok "the same folder under its own name" "set up for 'plain-2'" env DAILY_REVIEW_PROJECT=plain-2 bash "$DR" init

# Codex hand-off records, when this computer has them.
export CODEX_HANDOFF_HOME="$T/cx"; mkdir -p "$CODEX_HANDOFF_HOME"; stamp=$(date -u +%Y-%m-%dT%H:%MZ)
printf 'date,task,run,mode,effort,model,minutes,exit\n2020-01-01T00:00Z,old,build-1,build,high,m,9,0\n%s,alpha,fix-5,fix,high,m,12,0\n' "$stamp" > "$CODEX_HANDOFF_HOME/runs-log.csv"
printf 'date,task,run,mode,effort,model,minutes,exit\n%s,alpha,review-2,read,high,m,3,1\n' "$stamp" > "$CODEX_HANDOFF_HOME/runs-log-before-x.csv"
cd "$T/plain"; out=$(bash "$DR" collect)
for want in "Runs: 2. Minutes: 15. Ended with an error: 1." "alpha: 2 runs, reached round 5"; do n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $out"; fail=1; }; done

# Work on another branch counts, and plugin versions are read whatever marker stands before the name.
cd "$T/repo one"; cur=$(git rev-parse --abbrev-ref HEAD); before=$(bash "$DR" collect | sed -n 's/^Commits: \([0-9]*\) on all.*/\1/p')
git checkout -q -b side; git commit -q --allow-empty -m "side work"; git checkout -q "$cur"
cat > "$T/bin/claude" <<'CLAUDE'
#!/bin/sh
case "$*" in
  --version) echo "Claude ${DR_TOOL:-old}"; exit ;;
  "plugin list --json")
    case "$DR_LIST" in
      legacy|legacyerror|legacystderr) echo "error: unknown option '--json'" >&2; exit 1 ;;
      jsonstderr) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a","version":"1.0"}]'
                  printf 'Loading...\r\033[2K\033[1GError: unable to list project plugins\n' >&2 ;;
      textstderr|textnotice) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a"}]' ;;
      pathless) echo '[{"id":"demo@cat","enabled":true,"installPath":"","version":"1.0"},
                       {"id":"other@cat","enabled":false}]' ;;
      two|one) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a"},
                      {"id":"demo@cat","enabled":true,"installPath":"/b"}]' ;;
      badpath) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a","version":"1.0"},
                      {"id":"other@cat","enabled":true,"installPath":123,"version":"1.0"}]' ;;
      noisyempty) echo '[]'; echo 'Warning: update available' >&2 ;;
      partial) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a","version":"wrong"}]'; exit 1 ;;
      timeout) exit 124 ;;
      broken) echo '[{' ;;
      unknown) echo '{"plugins":[]}' ;;
      badrow) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a","version":"wrong"},{}]' ;;
      empty) echo '[]' ;;
      changed) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a","version":"new"}]' ;;
      *) echo '[{"id":"demo@cat","enabled":true,"installPath":"/a"},
                {"id":"demo@cat","enabled":true,"installPath":"/b"},
                {"id":"other@cat","enabled":false,"installPath":"/c","version":"0.4.0"}]' ;;
    esac ;;
  "plugin list")
    case "$DR_LIST" in
      textstderr|legacystderr) printf '> demo@cat\n  Version: 1.0\n'
                               printf 'Update available\n  \033[31m\342\234\226 eRrOr:\033[0m unable to list project plugins\n' >&2 ;;
      textnotice) printf '> demo@cat\n  Version: 1.0\n'
                  printf 'Update available\nWarning: previous error resolved\n' >&2 ;;
      pathless) printf '> other@cat\n  Version: 2.0\n' ;;
      two) printf '> demo@cat\n  Version: 1.0\n> demo@cat\n  Version: 2.0\n' ;;
      one) printf '> demo@cat\n  Version: 1.0\n' ;;
      legacyerror) printf '> demo@cat\n  Version: 1.0\n  Error: unable to list project plugins\n' ;;
      partial) printf '> demo@cat\n  Version: wrong\n'; exit 1 ;;
      timeout) exit 124 ;;
      junk) echo "unrecognized output" ;;
      short) printf '> other@cat\n  Version: 0.4.0\n' ;;
      valid) printf '* demo@cat\n  Version: 1.2.3\n> demo@cat\n  Version: 1.2.3\n' ;;
      *) printf "Installed plugins:\r\n\n  \342\235\257 demo@cat\n    Version: 1.2.3\n    Scope: user\n\n  > other@cat\n    Version: 0.4.0\n"
         [ "$DR_LIST" != textfail ] || exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
CLAUDE
export DR_LIST=legacy
out=$(bash "$DR" collect)
for want in "Commits: $((before + 1)) on all local branches, $before of them on the checked-out one." "- side: " "plugin demo@cat: 1.2.3" "plugin other@cat: 0.4.0"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect lacks '$want' -> $out"; fail=1; }; done
# Follow one project through collect and record. The text fallback has no installation paths.
cd "$T/plain"
DR_LIST=valid
t ok "JSON with missing versions and a duplicate install" "plugin demo@cat: 1.2.3" bash "$DR" collect
t ok "save the good list" "recorded" bash "$DR" record 0 none
saved_plugins() { grep '^plugin ' "$H/plain/environment.txt"; }
good="plugin demo@cat: 1.2.3
plugin other@cat: 0.4.0"
is "one row per plugin and version" "$(saved_plugins)" "$good"
# A review made by the old text reader could have recorded both copies.
echo "plugin demo@cat: 1.2.3" >> "$H/plain/environment.txt"
t ok "an old duplicate is not a removal" "No change in tools or plugin versions" bash "$DR" collect
t ok "save the normalized list" "recorded" bash "$DR" record 0 none
export DR_TOOL=updated
for DR_LIST in partial timeout broken unknown badrow junk short textfail; do
  t ok "review survives $DR_LIST" "Saved:" bash "$DR" collect
  is "$DR_LIST gives one warning" "$(grep -c 'Claude plugin list unavailable' <<< "$out")" 1
  is "$DR_LIST reports no plugin changes" "$(grep -E '^- (before|now): plugin ' <<< "$out")" ""
  t ok "record after $DR_LIST" "recorded" bash "$DR" record 0 none
  is "$DR_LIST keeps the last good list" "$(saved_plugins)" "$good"
  is "other tools still recorded after $DR_LIST" "$(grep '^claude:' "$H/plain/environment.txt")" "claude: Claude updated"
done
DR_LIST=changed
t ok "real changes after failure" "Changed since" bash "$DR" collect
is "one removal and one version change" "$(grep -E '^- (before|now): plugin ' <<< "$out")" "- before: plugin demo@cat: 1.2.3
- before: plugin other@cat: 0.4.0
- now: plugin demo@cat: new"
t ok "record changes" "recorded" bash "$DR" record 0 none
t ok "changes do not repeat" "No change in tools or plugin versions" bash "$DR" collect
DR_LIST=empty
t ok "successful empty list removes the last plugin" "- before: plugin demo@cat: new" bash "$DR" collect
t ok "record empty list" "recorded" bash "$DR" record 0 none
is "empty list persists" "$(saved_plugins)" ""
DR_LIST=two
t ok "two installations with distinct versions" "plugin demo@cat: 2.0" bash "$DR" collect
t ok "record both versions" "recorded" bash "$DR" record 0 none
both="plugin demo@cat: 1.0
plugin demo@cat: 2.0"
is "both versions saved" "$(saved_plugins)" "$both"
for DR_LIST in one legacyerror badpath jsonstderr textstderr legacystderr; do
  t ok "reject $DR_LIST" "Claude plugin list unavailable" bash "$DR" collect
  is "$DR_LIST reports no plugin changes" "$(grep -E '^- (before|now): plugin ' <<< "$out")" ""
  t ok "record after $DR_LIST" "recorded" bash "$DR" record 0 none
  is "$DR_LIST keeps both versions" "$(saved_plugins)" "$both"
done
DR_LIST=noisyempty
t ok "stderr warning does not hide successful empty JSON" "- before: plugin demo@cat: 2.0" bash "$DR" collect
t ok "record empty JSON despite warning" "recorded" bash "$DR" record 0 none
is "no plugins remain after successful empty JSON" "$(saved_plugins)" ""
DR_LIST=textnotice
t ok "a notice mentioning an error does not invalidate text" "- now: plugin demo@cat: 1.0" bash "$DR" collect
DR_LIST=pathless
t ok "collect accepts missing paths" "- now: plugin other@cat: 2.0" bash "$DR" collect
t ok "record versions without paths" "recorded" bash "$DR" record 0 none
is "JSON and text versions without paths" "$(saved_plugins)" "plugin demo@cat: 1.0
plugin other@cat: 2.0"
DR_LIST=valid
t ok "tools saves enabled plugins" "Saved:" bash "$DR" tools
DR_LIST=pathless
t ok "tools accepts missing and empty paths" "Saved:" bash "$DR" tools
for DR_LIST in jsonstderr legacystderr; do
  t no "tools refuses $DR_LIST" "Claude plugin list unavailable" bash "$DR" tools
done
DR_LIST=partial
t no "tools refuses a partial list" "Claude plugin list unavailable" bash "$DR" tools
is "failed tools report keeps its plugin list" "$(cat "$H/_shared/tools-plugins")" demo
DR_LIST=legacy
t ok "legacy Claude can still report unused tools" "Saved:" bash "$DR" tools
is "legacy text without enabled states keeps the enabled list" "$(cat "$H/_shared/tools-plugins")" demo
DR_LIST=legacyerror
t no "tools refuses legacy text containing an error" "Claude plugin list unavailable" bash "$DR" tools
rm -f "$H/_shared/tools-last" "$H/_shared/tools-plugins"
unset DR_LIST DR_TOOL
printf '#!/bin/sh\nexit 1\n' > "$T/bin/claude"

# A change written into another checkout: the main one stays as it was, and undo works there.
cd "$T/repo one"; git add -A; git commit -q -m "state" --allow-empty; git worktree add -q "$T/wt" -b wt-branch
git worktree add -q "$T/wt2" -b wt2-branch

# A lost project-root must not turn old records into a fresh set-up.
export DAILY_REVIEW_PROJECT=retry
retry="$H/retry"; mkdir -p "$retry/facts"; : > "$retry/notes.md"
echo "date,event,id,kind,title" > "$retry/history.csv"
t ok "retry an interrupted set-up" "set up for" bash "$DR" init
: > "$retry/project-root"
t ok "retry with an empty project-root" "set up for" bash "$DR" init
is "retry saved the project root" "$(cat "$retry/project-root")" "$(pwd -P)"
rm "$retry/project-root"
for f in lessons.md notes.md decisions.md ideas.md stuck.md history.csv; do echo keep >> "$retry/$f"; done
cp -R "$retry" "$T/saved"
t no "missing project-root with records" "project-root" bash "$DR" init
is "all records left alone" "$(diff -r "$T/saved" "$retry")" ""

# Propose and approve work even on a computer without Perl.
export DAILY_REVIEW_PROJECT=portable DAILY_REVIEW_MORE=1
P="$H/portable"; bash "$DR" init > /dev/null
bash "$DR" propose rule "Portable" portable.txt > /dev/null
portable=$(ls "$P/pending"); c="$P/pending/$portable"
echo Because > "$c/change.md"; echo portable > "$c/new/1"
printf '#!/bin/sh\nexit 127\n' > "$T/bin/perl"; chmod +x "$T/bin/perl"
t ok "approve without Perl" "applied" bash "$DR" approve "$portable"
is "file written without Perl" "$(cat portable.txt)" portable
t ok "propose without Perl" "staged" bash "$DR" propose rule "Another change" RULES.md
rm "$T/bin/perl"

# A file name can also be an option to echo.
bash "$DR" propose rule "Dash" -n > /dev/null
dash=$(ls "$P/pending" | tail -1); c="$P/pending/$dash"
echo Because > "$c/change.md"; echo branch > "$c/new/1"
t ok "approve -n in a worktree" "applied" bash "$DR" approve "$dash" --in "$T/wt"
is "only the worktree got -n" "$([ ! -e ./-n ] && cat "$T/wt/-n")" branch
t ok "undo -n in a worktree" "taken back" bash "$DR" undo "$dash" "done"
is "undo removed -n" "$([ ! -e "$T/wt/-n" ] && echo yes)" yes

# Check the whole list before writing even the first file.
export DAILY_REVIEW_PROJECT=lists DAILY_REVIEW_MORE=1
L="$H/lists"; bash "$DR" init > /dev/null
t no "two names for one file" "twice" bash "$DR" propose rule "Duplicate" RULES.md ./RULES.md
is "no duplicate staged" "$(ls "$L/pending")" ""
t no "two names for one new file" "twice" bash "$DR" propose rule "Duplicate" new/file ./new/file
mkdir plugins
if [ plugins -ef PLUGINS ]; then
  t no "one existing folder in different cases" "twice" bash "$DR" propose rule "Duplicate" plugins/NEW.md PLUGINS/NEW.md
fi
t no "a dot cannot name a new file" "file" bash "$DR" propose rule "Directory" new-folder/.
bash "$DR" propose rule "Both" first.txt second.txt > /dev/null
pair=$(ls "$L/pending" | tail -1); pairdir="$L/pending/$pair"
echo Because > "$pairdir/change.md"; echo one > "$pairdir/new/1"; echo two > "$pairdir/new/2"
cp "$pairdir/targets" "$T/both"
for damage in missing empty short unfinished repeated relative extra dot; do
  case "$damage" in
    missing) rm "$pairdir/targets" ;;
    empty) : > "$pairdir/targets" ;;
    short) head -1 "$T/both" > "$pairdir/targets" ;;
    unfinished) printf '%s' "$(cat "$T/both")" > "$pairdir/targets" ;;
    repeated) sed '2s/^2/1/' "$T/both" > "$pairdir/targets" ;;
    relative) { head -1 "$T/both"; printf '2\tsecond.txt\n'; } > "$pairdir/targets" ;;
    dot) { head -1 "$T/both"; printf '2\t%s/new-folder/.\n' "$PWD"; } > "$pairdir/targets" ;;
    extra) { head -1 "$T/both"; printf "2\t%s\tfield\n" "$PWD/second.txt"; } > "$pairdir/targets" ;;
  esac
  t no "$damage targets" "targets" bash "$DR" approve "$pair"
  is "$damage list stays pending and writes nothing" "$([ -d "$pairdir" ] && [ ! -e first.txt ] && [ ! -e second.txt ] && echo yes)" yes
  [ -d "$pairdir" ] || break
done

is "no directory created for a dot target" "$([ ! -e new-folder ] && echo yes)" yes

# Two distinct names when staged can coincide in the worktree.
bash "$DR" propose rule "Overlap" overlap.txt "$T/wt/overlap.txt" > /dev/null
over=$(ls "$L/pending" | tail -1); c="$L/pending/$over"
echo Because > "$c/change.md"; echo one > "$c/new/1"; echo two > "$c/new/2"
t no "same destination in the worktree" "twice" bash "$DR" approve "$over" --in "$T/wt"
is "neither copy was written" "$([ -e "$T/wt/overlap.txt" ] && echo written)" ""

mkdir "$T/repo one/linked"
if command -v cygpath > /dev/null; then
  "$(cygpath -u "$SYSTEMROOT")/System32/cmd.exe" //c mklink //J "$(cygpath -aw "$T/wt/linked")" "$(cygpath -aw "$T/repo one/linked")" > /dev/null 2>&1
else ln -s "$T/repo one/linked" "$T/wt/linked" 2>/dev/null; fi
if [ "$T/wt/linked" -ef "$T/repo one/linked" ]; then
  bash "$DR" propose rule "Redirect" "$T/external.txt" linked/sub/new.txt > /dev/null
  redir=$(ls "$L/pending" | tail -1); c="$L/pending/$redir"
  echo Because > "$c/change.md"; echo one > "$c/new/1"; echo two > "$c/new/2"
  t no "a link back to the main checkout" "outside" bash "$DR" approve "$redir" --in "$T/wt"
  is "neither the external file nor the linked folder was touched" "$([ ! -e "$T/external.txt" ] && [ ! -e linked/sub ] && echo yes)" yes
  t ok "a safe worktree and an external file" "applied" bash "$DR" approve "$redir" --in "$T/wt2"
  is "both destinations" "$(cat "$T/external.txt" "$T/wt2/linked/sub/new.txt")" "$(printf 'one\ntwo')"
  t ok "undo both destinations" "taken back" bash "$DR" undo "$redir" "done"
else echo "SKIP: cannot make a folder link in the worktree"; fi

# An existing folder below a link. On Windows pwd -P misses this only when the link leads to another drive:
# on GitHub's runners the temporary folder is on C: and RUNNER_TEMP on D:.
away="$T/away"
if command -v cygpath > /dev/null && [ -n "${RUNNER_TEMP:-}" ]; then
  away="$(cygpath -u "$RUNNER_TEMP")/dr-away"; rm -rf "$away"
  is "the link leads to another drive" "$([ "$(cygpath -m "$away" | cut -c1)" != "$(cygpath -m "$T" | cut -c1)" ] && echo yes)" yes
fi
mkdir -p "$away/sub"
link() { # link <new link> <folder>
  if command -v cygpath > /dev/null; then "$(cygpath -u "$SYSTEMROOT")/System32/cmd.exe" //c mklink //J "$(cygpath -aw "$1")" "$(cygpath -aw "$2")" > /dev/null 2>&1
  else ln -s "$2" "$1"; fi
}
link "$T/wt/far" "$away"; link "$T/home-link" "$H"
if [ "$T/wt/far" -ef "$away" ] && [ "$T/home-link" -ef "$H" ]; then
  bash "$DR" propose rule "Far" far/sub/new.txt > /dev/null
  far=$(ls "$L/pending" | tail -1); c="$L/pending/$far"; echo Because > "$c/change.md"; echo one > "$c/new/1"
  t no "an existing folder below a link out of the worktree" "outside" bash "$DR" approve "$far" --in "$T/wt"
  is "nothing was written there" "$(ls "$away/sub")" ""
  t no "daily-review's own folder by another name" "own folder" bash "$DR" propose rule "Own" "$T/home-link/lists/lessons.md"
else echo "SKIP: cannot make a folder link"; fi
rm -f "$T/wt/far" "$T/home-link"
[ "$away" = "$T/away" ] || rm -rf "$away"
unset DAILY_REVIEW_PROJECT DAILY_REVIEW_MORE

DAILY_REVIEW_MORE=1 bash "$DR" propose rule "A rule for a branch" RULES.md > /dev/null; idw=$(ls "$R/pending"); Cw="$R/pending/$idw"
sed -i.bak 's/^(the lesson behind it.*/Because./' "$Cw/change.md"; echo "rule for the branch" >> "$Cw/new/1"; mainbefore=$(cat RULES.md)
t no "approve --in without a folder" "the folder must exist" bash "$DR" approve "$idw" --in "$T/nowhere"
t no "approve --in the project itself" "names the project folder itself" bash "$DR" approve "$idw" --in .
# The project folder under another name, a folder that is no checkout of it, and a folder inside a checkout are refused.
ln -s "$T/repo one" "$T/alias" 2> /dev/null; [ ! "$T/alias" -ef "$T/repo one" ] || t no "approve --in an alias of the project" "names the project folder itself" bash "$DR" approve "$idw" --in "$T/alias"
[ ! "$T/REPO ONE" -ef "$T/repo one" ] || t no "approve --in the project in other letters" "names the project folder itself" bash "$DR" approve "$idw" --in "$T/REPO ONE"
mkdir -p "$T/loose" "$T/wt/inner"; cp RULES.md "$T/loose/"; git init -q "$T/stranger"; cp RULES.md "$T/stranger/"
for bad in loose stranger wt/inner; do t no "approve --in $bad" "not the top folder of a Git worktree of this project" bash "$DR" approve "$idw" --in "$T/$bad"; done
# A refusal leaves the change as it was staged: the next try with another folder goes to that folder.
echo "changed there" >> "$T/wt2/RULES.md"
t no "approve --in a worktree whose file differs" "changed since" bash "$DR" approve "$idw" --in "$T/wt2"
t ok "approve --in a worktree" "applied" bash "$DR" approve "$idw" --in "$T/wt"
is "the main checkout is untouched" "$(cat RULES.md)" "$mainbefore"
n=$((n + 1)); grep -q "rule for the branch" "$T/wt/RULES.md" || { echo "FAIL: the worktree did not get the change"; fail=1; }
n=$((n + 1)); ! grep -q "rule for the branch" "$T/wt2/RULES.md" || { echo "FAIL: the first worktree got the change"; fail=1; }
t ok "undo in the worktree" "taken back" bash "$DR" undo "$idw" "not wanted"
is "the worktree file is back" "$(cat "$T/wt/RULES.md")" "$mainbefore"
# A file staged under another spelling of the project folder still goes into the worktree, not the main checkout.
if [ "$T/alias" -ef "$T/repo one" ]; then
  DAILY_REVIEW_MORE=1 bash "$DR" propose rule "Another spelling" "$T/alias/RULES.md" > /dev/null; ida=$(ls "$R/pending"); Ca="$R/pending/$ida"
  sed -i.bak 's/^(the lesson behind it.*/Because./' "$Ca/change.md"; echo "spelled otherwise" >> "$Ca/new/1"
  t ok "approve --in, another spelling" "applied" bash "$DR" approve "$ida" --in "$T/wt"
  is "the main checkout is untouched again" "$(cat RULES.md)" "$mainbefore"
  n=$((n + 1)); grep -q "spelled otherwise" "$T/wt/RULES.md" || { echo "FAIL: the worktree did not get the other spelling"; fail=1; }
fi

# A project folder that holds its one repository one level down: its commits count. With two, none is guessed.
practice() {
  is "$1: change notes" "$(grep '^- Change notes:' <<< "$out")" "- Change notes: $2"
  is "$1: tests" "$(grep '^- Tests:' <<< "$out")" "- Tests: $3"
  is "$1: automatic checks" "$(grep '^- Automatic checks:' <<< "$out")" "- Automatic checks: $4"
}
holder="$T/project [one]"; code="repo [app]"
mkdir -p "$holder/$code" && cd "$holder/$code" && git init -q . || exit 1
git config user.name t; git config user.email t@example.com; git config core.autocrlf false
mkdir -p plugins/a/tests .github/workflows; touch plugins/a/CHANGELOG.md .github/workflows/test.yml
echo doc > README.md; git add .; git commit -q -m "inner work"
bash "$DR" init > /dev/null; out=$(bash "$DR" collect)
notes="plugins/a/CHANGELOG.md (last changed 0 days ago, 0 commits since)"
practice "repository at the top" "$notes" plugins/a/tests .github/workflows
cd "$holder"; echo top > AGENTS.md; bash "$DR" init > /dev/null
out=$(bash "$DR" collect)
practice "one repository below" "$code/$notes" "$code/plugins/a/tests" "$code/.github/workflows"
for want in "Repository: $code" "Commits: 1 on all local branches" "inner work" "$code/README.md (last changed 0 days ago, 0 commits since)" "AGENTS.md (outside the repository)"; do
  n=$((n + 1)); grep -qF -- "$want" <<< "$out" || { echo "FAIL: collect one level up lacks '$want' -> $out"; fail=1; }; done
mkdir -p test .github/workflows; touch HISTORY.md; out=$(bash "$DR" collect)
practice "project takes precedence" "HISTORY.md (outside the repository)" test .github/workflows
mkdir -p "$T/several"; cd "$T/several"; bash "$DR" init > /dev/null
for child in "first [copy]" test; do
  git init -q "$child"; git -C "$child" config core.autocrlf false
  mkdir -p "$child/tests"; touch "$child/CHANGELOG.md" "$child/x.test.ts" "$child/.gitlab-ci.yml"
done
out=$(bash "$DR" collect); n=$((n + 1)); ! grep -q "^Commits:" <<< "$out" || { echo "FAIL: a repository was guessed among two"; fail=1; }
practice "several repositories" none "no tests folder found" "none found"
git init -q . && git config core.autocrlf false || exit 1
out=$(bash "$DR" collect)
practice "several repositories inside a Git project" none "no tests folder found" "none found"

mkdir -p "$T/hidden"; cd "$T/hidden"; bash "$DR" init > /dev/null
git init -q .backend && git -C .backend config core.autocrlf false || exit 1
mkdir -p .backend/.github/workflows
out=$(bash "$DR" collect)
is "one hidden repository" "$(grep '^- Automatic checks:' <<< "$out")" "- Automatic checks: .backend/.github/workflows"
out=$(bash -O dotglob "$DR" collect)
is "one hidden repository with dotglob" "$(grep '^Repository:' <<< "$out")" "Repository: .backend"
git init -q frontend && git -C frontend config core.autocrlf false || exit 1
touch .backend/x.test.ts frontend/CHANGELOG.md
out=$(bash "$DR" collect)
is "hidden and visible repositories are both counted" "$(grep '^Repository:' <<< "$out")" ""
practice "hidden and visible repositories" none "no tests folder found" "none found"

mkdir -p "$T/beside"; cd "$T/beside"; bash "$DR" init > /dev/null; out=$(bash "$DR" collect)
practice "empty folder" none "no tests folder found" "none found"
touch .env.test.local .env.test.example
out=$(bash "$DR" collect)
practice "environment files" none "no tests folder found" "none found"
rm .env.test.local .env.test.example
mkdir -p node_modules/tests node_modules/.git src/lib/.git
touch node_modules/CHANGELOG.md node_modules/.gitlab-ci.yml node_modules/x.test.ts src/lib/.git/test_x.py
out=$(bash "$DR" collect)
practice "dependencies and Git metadata only" none "no tests folder found" "none found"
mkdir -p src/lib/util
for file in x.test.ts x_test.go test_x.py lib/util/x.spec.ts; do
  touch "src/$file"; out=$(bash "$DR" collect)
  is "test beside code: $file" "$(grep '^- Tests:' <<< "$out")" "- Tests: src/$file"
  rm "src/$file"
done
cd "$T/repo one"

# Unused tools. Records of two projects, app and site: what each chat was offered, and what it used.
export CLAUDE_CONFIG_DIR="$T/tools home"; P="$CLAUDE_CONFIG_DIR/projects"; mkdir -p "$P/app" "$P/site" "$P/new" "$T/app" "$T/site" "$T/new"
native() { p=$(cd "$1" && pwd -P); case "$p" in /?/*) command -v cygpath > /dev/null 2>&1 && p=$(cygpath -m "$p") ;; esac; printf '%s' "$p"; }
for x in app site new; do cd "$T/$x"; bash "$DR" init > /dev/null; done
echo 'Use the drawing plugin for pictures.' > "$T/app/AGENTS.md"
row() { printf '{"type":"%s","sessionId":"%s","cwd":"%s","timestamp":"2026-01-%sT08:00:00.000Z","uuid":"%s",%s}\n' "$1" "$2" "$where" "$day" "$2-$RANDOM$RANDOM$RANDOM" "$3"; }
offer() { # offer <session> <deferred tool names> <skills>: the lists Claude Code records at the start of a chat
  row attachment "$1" '"attachment":{"type":"prompt_snapshot","tools":[{"name":"Bash","description":"d"},{"name":"mcp__big__do","description":"'"$(printf 'x%.0s' $(seq 1 4000))"'"}]}'
  row attachment "$1" '"attachment":{"type":"deferred_tools_delta","addedNames":['"$2"'],"addedLines":['"$2"']}'
  row attachment "$1" '"attachment":{"type":"mcp_instructions_delta","addedNames":["claude.ai Mail"],"addedBlocks":["## claude.ai Mail\n'"$(printf 'y%.0s' $(seq 1 380))"'"]}'
  row attachment "$1" '"attachment":{"type":"agent_listing_delta","addedTypes":["Explore","helper:worker"],"addedLines":["- Explore: x","- helper:worker: y"]}'
  row attachment "$1" '"attachment":{"type":"skill_listing","content":"'"$(for s in $3; do printf -- '- %s: what it does\\n' "$s"; done)"'","names":['"$(for s in $3; do printf '"%s",' "$s"; done | sed 's/,$//')"']}'
}
typed() { for k in $(seq 1 "$2"); do row user "$1" '"message":{"role":"user","content":"please do it"}'; done; }
used() { row assistant "$1" '"message":{"role":"assistant","content":[{"type":"tool_use","id":"'"$2"'","name":"'"$3"'","input":'"$4"'}],"usage":{"input_tokens":2,"cache_creation_input_tokens":1000,"cache_read_input_tokens":500}}'; }
D1='"mcp__claude_ai_Mail__send","mcp__claude_ai_Mail__read","mcp__0a1b2c3d-1111-2222-3333-444455556666__draw","mcp__plugin_legal_box__get","mcp__shared__go","mcp__claude_ai_Blocked_One__go","mcp__ccd_window__go","mcp__claude_ai_Twin__a","mcp__claude_ai_Twin__b","mcp__claude_ai_Twin__c","mcp__99999999-1111-2222-3333-444455556666__a","mcp__99999999-1111-2222-3333-444455556666__b","mcp__99999999-1111-2222-3333-444455556666__c"'
K1="legal:brief drawing:sketch typed:run bare:only helper:x flow:y hooked:z built-in mine rare:one off:one removed:one anthropic-skills:pdf bundled:one"
where=$(native "$T/app"); mkdir -p "$CLAUDE_CONFIG_DIR/skills/mine"; echo x > "$CLAUDE_CONFIG_DIR/skills/mine/SKILL.md"
for i in 1 2 3; do day=0$i; { offer "a$i" "$D1" "$K1 gone:away"; typed "a$i" 4; } > "$P/app/a$i.jsonl"; done
day=04; { offer a4 "$D1" "$K1"; typed a4 1
  used a4 u1 mcp__shared__go '{}'; used a4 u7 mcp__99999999-1111-2222-3333-444455556666__a '{}'; used a4 u8 Skill '{"skill":"off:one"}'; used a4 u2 Skill '{"skill":"only"}'; used a4 u3 Workflow '{"name":"flow:y"}'
  row user a4 '"message":{"role":"user","content":"<command-name>/typed:run</command-name>"}'
  used a4 u4 Bash '{"command":"echo \"name\":\"mcp__big__do\" legal:brief"}'
  used a4 u5 Bash '{"command":"cat /c/x/plugins/cache/shop/legal/1.0/skills/brief/SKILL.md"}'; } > "$P/app/a4.jsonl"
mkdir -p "$P/app/a4/subagents"; used a4 u6 Agent '{"subagent_type":"helper:worker"}' > "$P/app/a4/subagents/agent-1.jsonl"
cp "$P/app/a4.jsonl" "$P/app/a4-copy.jsonl"; touch "$P/app/a4-copy.jsonl"
where=$(native "$T/site"); for i in 1 2 3 4 5; do day=1$i; { offer "s$i" '"mcp__shared__go"' "rare:one"; typed "s$i" 1; } > "$P/site/s$i.jsonl"; done
where=$(native "$T/new"); day=20; { offer n1 '"mcp__fresh__go"' "fresh:one bundled:one"; typed n1 30; } > "$P/new/n1.jsonl"
for x in alpha beta; do mkdir -p "$P/$x"; where=/somewhere/$x; for i in 1 2 3; do day=0$i; { offer "$x$i" "\"mcp__only_${x}__go\"" "rare:one"; typed "$x$i" 4; } > "$P/$x/$i.jsonl"; done; done   # folders that are not set up
where=/somewhere/gamma; mkdir "$P/gamma"; { offer g1 '"mcp__once__go"' "rare:one"; typed g1 6; } > "$P/gamma/g1.jsonl"; cp "$P/gamma/g1.jsonl" "$P/gamma/g2.jsonl"   # one chat, copied
mkdir -p "$T/inst/hooked/hooks" "$T/inst/silent"; echo '{}' > "$T/inst/hooked/hooks/hooks.json"
list='['; for x in hooked silent legal drawing typed bare helper flow rare fresh gone; do list="$list
  {
    \"id\": \"$x@shop\",
    \"enabled\": true,
    \"installPath\": \"$(native "$T/inst")/$x\"
  },"; done
printf '%s\n' "$list" '{"id":"off@shop","enabled":false,"installPath":"/x"}]' > "$T/plugins.json"
echo '{"deniedMcpServers":[{"serverName":"claude.ai Blocked One"}]}' > "$CLAUDE_CONFIG_DIR/settings.json"
printf '#!/bin/sh\ncase "$*" in "plugin list --json") cat "%s" ;; *) exit 1 ;; esac\n' "$T/plugins.json" > "$T/bin/claude"
cd "$T/plain"; out=$(bash "$DR" tools 2>&1)
has() { n=$((n + 1)); grep -qF -- "$2" <<< "$(part "$1")" || { echo "FAIL: tools, '$1' lacks '$2' -> $out"; fail=1; }; }
hasnt() { n=$((n + 1)); ! grep -qF -- "$2" <<< "$(part "$1")" || { echo "FAIL: tools, '$1' shows '$2' -> $out"; fail=1; }; }
C="Never used"
has "$C" "connector big: offered in 17 chats, last on 2026-01-20, about 1,0"; has "$C" "connector only_alpha: offered in 3 chats"; has "$C" "connector only_beta: offered in 3 chats"; has "Too new to judge" "connector once"
has "$C" "connector Mail: offered in 17 chats, last on 2026-01-20, about 1"
has "$C" "connector 0a1b2c3d-1111-2222-3333-444455556666: offered in 4 chats"
has "$C" "plugin legal: offered in 4 chats"; has "$C" "Its files were opened directly in 1 chat"
has "$C" "plugin rare: offered in 16 chats"
has "$C" "Named in the instructions of: app"
has "$C" "plugin hooked: offered in 4 chats"; has "$C" "It also works through hooks"
has "$C" "skill mine: offered in 4 chats"
for x in "connector shared" "plugin typed" "plugin bare" "plugin helper" "plugin flow" "plugin gone" built-in fresh "plugin silent" "plugin off" "plugin removed" Blocked Twin 99999999 "connector ccd_window" "plugin anthropic-skills"; do hasnt "$C" "$x"; done
has "Used, but not in every project" "connector shared: not used in site (5 chats)"
has "Too new to judge" "plugin fresh"; has "Too new to judge" "connector fresh"
has "In use" "connector shared: 1 time, last on 2026-01-04"   # a copied chat repeats the same call: it is counted once
has "In use" "plugin typed: 1 time"; has "In use" "plugin helper: 1 time"; has "In use" "plugin flow: 1 time"; has "In use" "plugin bare: 1 time"
has "Cannot be judged" "silent"; has "In use" "connector Twin: 1 time"   # the desktop app writes an id where the terminal writes a name
has "Parts of the Claude app" "ccd_window"; has "Parts of the Claude app" "anthropic-skills"
has "$C" "plugin bundled"   # comes with the app: it is in no list of plugins, but the newest chat has it
for x in "plugin off (used 1 time, last on 2026-01-04)" "plugin removed" "connector Blocked One"; do has "Already off" "$x"; done
has "Size of a new chat" "app: 1,502 tokens"
n=$((n + 1)); [ -s "$H/_shared/tools-$(date -u +%Y-%m-%d).md" ] || { echo "FAIL: the report on tools was not saved"; fail=1; }
is "the report writes nothing where it runs" "$(ls "$T/plain")" "$(ls "$T/plain" | grep -v tools)"
echo '0a1b2c3d drawing board' > "$H/_shared/connector-names.txt"; out=$(bash "$DR" tools 2>&1); has "$C" "connector drawing board: offered in 4 chats"
for i in 1 2; do rm "$P/app/a$i.jsonl"; done; rm -r "$P/site" "$P/app/a4-copy.jsonl"; out=$(bash "$DR" tools 2>&1); hasnt "$C" "plugin legal"; has "Too new to judge" "plugin legal"
rm -r "$P"/*; t ok "tools without records" "No chat in the records" bash "$DR" tools

# Collect says when the report is due: at first, after 30 days, and a week after a plugin was added.
cd "$T/app"; due="The report on unused tools is due"
t ok "the report on tools is fresh" "Environment" bash "$DR" collect; n=$((n + 1)); ! grep -qF "$due" <<< "$out" || { echo "FAIL: the report on tools is due right after it was made"; fail=1; }
is "a fresh report has no advice" "$(grep -E '^## Unused tools|dr\.sh tools' <<< "$out")" ""
ago() { echo $(( $(date -u +%s) - $1 * 86400 )) > "$H/_shared/tools-last"; }
ago 30; t ok "the report on tools after a month" "$due (it was last made 30 days ago). Run: dr.sh tools" bash "$DR" collect
ago 8; out=$(bash "$DR" collect); n=$((n + 1)); ! grep -qF "$due" <<< "$out" || { echo "FAIL: due after 8 days with nothing new"; fail=1; }
grep -v '^legal' "$H/_shared/tools-plugins" > "$T/p" && cp "$T/p" "$H/_shared/tools-plugins"
ago 7; last_report=$(cat "$H/_shared/tools-last")
out=$(CLAUDE_CONFIG_DIR="$T/missing" bash "$DR" collect)
blocked_report "custom folder overrides the existing default" "no session records at $T/missing/projects" "$last_report"
out=$(without_perl collect)
blocked_report "seven-day plugin check without Perl" "Perl is needed to check for new plugins" "$last_report"
t ok "the report on tools after a new plugin" "$due (new since the last one: legal). Run: dr.sh tools" bash "$DR" collect
ago 3; out=$(bash "$DR" collect); n=$((n + 1)); ! grep -qF "$due" <<< "$out" || { echo "FAIL: due 3 days after the last one"; fail=1; }
out=$(without_perl collect)
is "no plugin check before a week even without Perl" "$(grep -E '^## Unused tools|dr\.sh tools' <<< "$out")" ""
rm "$H/_shared/tools-last"; t ok "the report on tools for the first time" "$due" bash "$DR" collect
printf '#!/bin/sh\nexit 1\n' > "$T/bin/claude"
t ok "no advice while the plugin list is unavailable" "Cannot make the report on unused tools: the Claude plugin list is unavailable." bash "$DR" collect
# A real claude can lie beside git, so hide the command instead of only removing the stand-in.
without_claude() {
  bash -c 'command() { [ "$*" != "-v claude" ] && builtin command "$@"; }
           claude() { return 127; }
           . "$0" "$@"' "$DR" "$@"
}
cp "$H/_shared/tools-plugins" "$T/p"
t ok "advice where there is no claude command" "$due" without_claude collect
t ok "tools works without a claude command" "No chat in the records" without_claude tools
is "tools without a claude command keeps the enabled list" "$(cat "$H/_shared/tools-plugins")" "$(cat "$T/p")"; rm "$H/_shared/tools-last"
unset CLAUDE_CONFIG_DIR; cd "$T/repo one"

# The session line: silent where the project is not set up, one line where it is.
HOOK="$(dirname "$DR")/../../hooks/session-line.sh"
cd "$T/other"; is "the session line in a project that is not set up" "$(echo '{}' | bash "$HOOK")" ""
cd "$T/repo one"; t ok "the session line" "daily-review" bash -c "echo '{}' | bash '$HOOK'"
# It also says when the report on unused tools is due, so that this does not hang on a scheduled review. Once a week at most.
due="report on unused tools is due"; line() { out=$(echo '{}' | bash "$HOOK" 2>&1); n=$((n + 1)); grep -qF "$due" <<< "$out"; }
rm -f "$H/_shared/tools-last" "$H/_shared/tools-told"; line || { echo "FAIL: the session line does not say that the report was never made -> $out"; fail=1; }
! line || { echo "FAIL: the session line says it twice in a week"; fail=1; }
ago 31; echo $(( $(date -u +%s) - 8 * 86400 )) > "$H/_shared/tools-told"; line || { echo "FAIL: the session line does not say it again after a week -> $out"; fail=1; }
rm "$H/_shared/tools-told"; ago 29; ! line || { echo "FAIL: the session line says it before a month has passed"; fail=1; }
[ "$fail" = 0 ] && echo "dr-test: $n checks passed" || { echo "dr-test: FAILED"; exit 1; }
