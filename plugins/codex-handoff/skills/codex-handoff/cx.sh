#!/usr/bin/env bash
# Run Codex once and keep its files together. Windows (Git Bash), macOS and Linux.
# Usage: cx.sh check
#        cx.sh plans    (the subscriptions and modes the user saved in plans.md)
#        cx.sh limits   (how much of the ChatGPT plan Codex has used, and how careful to be with it)
#        [CX_EFFORT=medium|high|xhigh|max] [CX_MODEL=name] cx.sh build|read|fix <run-folder> <name> <work-folder> [session-id, for fix]
# Run folders live in ~/codex-handoff/runs and worktrees in ~/codex-handoff/worktrees.
# CODEX_HANDOFF_HOME moves the whole folder; CODEX_HANDOFF_WORKTREES moves only the worktrees. Both must be full paths.
# Reads <run-folder>/<name>-brief.md. Writes <name>-run.txt (mode and work folder), <name>.md (the answer), <name>.jsonl, <name>-stderr.txt, <name>-exit.txt.
# Adds one line per run to runs-log.csv in the codex-handoff folder. Exit 3 means Codex's usage limit was reached.
set -u
die() { echo "cx: $*" >&2; exit 2; }
if (pwd -W) >/dev/null 2>&1; then  # Git Bash on Windows: C:/... paths, where upper and lower case are the same
  here() { pwd -W; }; norm() { tr 'A-Z' 'a-z'; }; spelled() { cygpath -m "$1"; }
else here() { pwd -P; }; norm() { cat; }; spelled() { echo "$1"; }; fi
# True if $1 is inside $2. A folder reached through a link (a Windows junction, even to another drive) can be
# reported by its own path or by the link's, so callers check both.
under() { case "$(norm <<< "$1")" in "$(norm <<< "$2")"/*) return 0 ;; esac; return 1; }
# Apps started from the desktop often miss these folders, where the Codex installers put it.
PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$HOME/AppData/Local/Programs/OpenAI/Codex/bin:$HOME/AppData/Roaming/npm"
# A new Mac has a git command that only offers to install the real one, so run it.
git --version >/dev/null 2>&1 || die "Git is not installed, or its installation is not finished"
codex=$(command -v codex.exe || command -v codex.cmd || command -v codex) || die "Codex is not installed"
H=${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}; WT=${CODEX_HANDOFF_WORKTREES:-}
for d in "$H" ${WT:+"$WT"}; do case "$d" in /*|[A-Za-z]:[/\\]*) ;; *) die "CODEX_HANDOFF_HOME and CODEX_HANDOFF_WORKTREES must be full paths: $d" ;; esac; done
mkdir -p "$H/runs" || die "cannot create $H/runs"
home=$(cd "$H" && here) || die "cannot open $H"
# Resolve the worktrees folder from the resolved home, so a link to the home folder (a Windows junction) works as in 1.2.0.
WT=${WT:-$home/worktrees}; mkdir -p "$WT" || die "cannot create $WT"
wthome=$(cd "$WT" && here) || die "cannot open $WT"
homel=$(spelled "$H"); wtl=$(spelled "${CODEX_HANDOFF_WORKTREES:-$H/worktrees}")  # the same folders as spelled, links not followed
if timeout --version 2>/dev/null | grep -q GNU; then limited() { timeout --kill-after=5 "$@"; }
elif command -v perl >/dev/null; then  # macOS has no timeout command
  limited() { perl -e 'my $t = shift; my $p = fork; if (!$p) { setpgrp(0, 0); exec @ARGV or exit 127 }
    $SIG{ALRM} = sub { kill "TERM", -$p; sleep 5; kill "KILL", -$p; exit 124 };
    alarm $t; waitpid $p, 0; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"; }
else die "no way to set a time limit: install GNU timeout or perl"; fi
# Runs must use the ChatGPT plan. An API key is billed per use, and these variables would override the sign-in or the address.
unset CODEX_API_KEY OPENAI_API_KEY OPENAI_BASE_URL
signed_in() {
  for config in "${CODEX_HOME:-$HOME/.codex}/config.toml" /etc/codex/config.toml "${PROGRAMDATA:-/none}/OpenAI/Codex/config.toml"; do
    if [ -f "$config" ] && grep -qE '^[^#]*(openai|chatgpt)_base_url' "$config"; then
      die "settings problem: $config sends Codex to another address (a base_url line), so runs may not use the ChatGPT plan"
    fi
  done
  # Never print the status itself: it can show part of a key.
  status=$(limited 60 "$codex" login status 2>&1 </dev/null); rc=$?
  case "$status" in
    *[Nn]"ot logged in"*) die "sign-in problem: Codex is not signed in ($codex)" ;;
    *"using ChatGPT"*) [ "$rc" -eq 0 ] && return ;;
    *"API key"*|*"access token"*) die "sign-in problem: Codex is signed in another way than with ChatGPT, so runs could be billed per use" ;;
  esac
  die "sign-in problem: could not tell whether Codex is signed in (exit $rc). Don't sign in again before finding out why"
}
sessions="${CODEX_HOME:-$HOME/.codex}/sessions"
# The newest usage reading Codex saved, as "<time> <the rate_limits record>". Only that record is read, never the conversation.
reading() {
  [ -d "$sessions" ] || return 0
  find "$sessions" -name 'rollout-*.jsonl' 2>/dev/null | sort | tail -30 | while IFS= read -r f; do
    awk '/"rate_limits":\{/ && (/"limit_id":"codex"/ || !/"limit_id"/) { l = $0 } END { if (l) print l }' "$f"
  done | sed -n 's/^{"timestamp":"\([^"]*\)".*\("rate_limits":{.*\)$/\1 \2/p' | sort | tail -1
}
windows() { grep -oE '"(primary|secondary)":\{[^}]*\}' <<< "$1"; }
field() { sed -n "s/.*\"$1\":\([0-9]*\).*/\1/p" <<< "$2"; }
# used <reading> <minutes>: percent used in the window of that length, or n/a when it isn't reported or its reset time has passed.
used() {
  w=$(windows "$1" | grep "\"window_minutes\":$2[,}]" | head -1); u=$(field used_percent "$w"); r=$(field resets_at "$w")
  if [ -n "$u" ] && [ -n "$r" ] && [ "$r" -gt "$(date +%s)" ]; then echo "$u%"; else echo n/a; fi
}
when() { date -u -d "@$1" '+%Y-%m-%d %H:%M UTC' 2>/dev/null || date -u -r "$1" '+%Y-%m-%d %H:%M UTC'; }
# The user's subscriptions and the modes they chose for them, saved once in plans.md.
plans() {
  p=$(sed -n 's/.*"plan_type":"\([^"]*\)".*/\1/p' <<< "$(reading)"); [ -z "$p" ] || echo "cx: Codex reports the ChatGPT plan as: $p"
  if [ ! -s "$home/plans.md" ]; then
    echo "cx: plans not set. Ask the user which Claude and ChatGPT plans they have and which runs out first, let them choose the modes, then save $home/plans.md"; return
  fi
  echo "cx: the user's plans and modes ($home/plans.md):"; cat "$home/plans.md"
  for want in 'tighter: codex|claude|neither|unknown' 'budget: Codex-first|Claude-first|Best value|Max quality' 'lead: Auto|Supervisor|Lead'; do
    key=${want%%:*}; values=${want#*: }
    tr -d '\r' < "$home/plans.md" | grep -qiE "^$key: *($values) *\$" || echo "cx: plans.md needs a line '$key:' with one of: $values"
  done
}
if [ "${1:-}" = plans ]; then plans; exit 0; fi
if [ "${1:-}" = limits ]; then
  rd=$(reading); now=$(date +%s); step=0; unknown=no
  [ -n "$rd" ] || { echo "cx: Codex usage is unknown: no usage record in $sessions. Say so, don't guess"; exit 0; }
  echo "cx: Codex usage, last recorded ${rd%% *} (UTC)"
  while IFS= read -r w; do
    u=$(field used_percent "$w"); m=$(field window_minutes "$w"); r=$(field resets_at "$w"); [ -n "$u" ] && [ -n "$m" ] || continue
    case "$m" in 300) label="5 hours" ;; 10080) label=week ;; *) label="$m minutes" ;; esac
    if [ -z "$r" ] || [ "$r" -le "$now" ]; then
      echo "  $label: unknown. The last record ($u% used) is older than its reset time. Don't assume the window has reset: ask the user"
      unknown=yes; continue
    fi
    gone=$(( (m * 60 - (r - now)) * 100 / (m * 60) )); [ "$gone" -ge 0 ] || gone=0; [ "$gone" -le 99 ] || gone=99
    echo "  $label: $u% used, $gone% of the time gone, resets $(when "$r")"
    s=0
    if [ "$m" -ge 1440 ]; then  # pace only means something for a window of a day or more
      left=$(( (100 - u) * 100 / (100 - gone) ))  # under 100: usage is running ahead of the clock
      [ "$left" -ge 80 ] || s=1; [ "$left" -ge 50 ] || s=2
    fi
    [ "$u" -lt 85 ] || s=3
    [ "$s" -le "$step" ] || step=$s
  done < <(windows "$rd")
  if grep -qE '"(has_credits|unlimited)":true' <<< "$rd"; then
    echo "  Extra credits are on: Codex can keep running past the plan's allowance and spend them. Tell the user"
  fi
  [ -n "$(find "$sessions" -name 'rollout-*.jsonl' -mmin -180 2>/dev/null | head -1)" ] || echo "  This record is over 3 hours old. Codex use elsewhere since then isn't counted"
  if [ "$unknown" = no ] && grep -q '"rate_limit_reached_type":"' <<< "$rd"; then echo "cx: step 4: the limit is reached. Stop, save progress and report. Never assume a reset"; exit 0; fi
  case "$step$unknown" in
    0yes) echo "cx: step unknown: tell the user the usage is unknown before a long or Big run" ;;
    0no) echo "cx: step 0: on pace. Use the modes that were chosen" ;;
    1*) echo "cx: step 1: ahead of pace. Claude builds; Codex proposes and reviews" ;;
    2*) echo "cx: step 2: far ahead of pace. Codex only for Big decisions, reviews of risky changes and blind judging" ;;
    3*) echo "cx: step 3: 85% or more used. Ask the user before any Codex run" ;;
  esac
  exit 0
fi
env_files() { grep -iE '(^|/)(\.env|\.dev\.vars)(\.[^/]*)?$' | grep -qivE '\.(example|sample|template)$'; }
if [ "${1:-}" = check ]; then
  limited 60 "$codex" --version || die "Codex is installed but does not start"
  signed_in
  echo "cx: ready. Codex is $codex, signed in with ChatGPT. Files go in $home, worktrees in $wthome"
  plans
  exit 0
fi
[ $# -ge 4 ] || die "usage: cx.sh check, cx.sh plans, cx.sh limits, or cx.sh build|read|fix <run-folder> <name> <work-folder> [session-id]"
mode=$1 run=$2 name=$3 work=$4 session=${5:-}
case "$name" in ''|[.-]*|*[!A-Za-z0-9._-]*) die "run name may only use letters, digits, dot, dash and underscore, and starts with a letter or digit: $name" ;; esac
run=$(cd "$run" 2>/dev/null && here) || die "no such run folder: $2"
brief="$run/$name-brief.md"
[ -s "$brief" ] || die "missing or empty brief: $brief"
under "$run" "$home/runs" || under "$run" "$homel/runs" || die "run folder must be under $home/runs: $run"
for f in .jsonl .md -stderr.txt -exit.txt -run.txt; do [ ! -e "$run/$name$f" ] || die "'$name' was already used in this run folder: pick a new name"; done
cd "$work" || die "no such folder: $work"
work=$(here)
# A linked worktree has its own git dir; the main checkout's git dir is the shared one.
linked=no
if gitdir=$(git rev-parse --path-format=absolute --git-dir 2>/dev/null); then
  common=$(git rev-parse --path-format=absolute --git-common-dir) || die "cannot identify shared Git directory"
  [ "$gitdir" != "$common" ] && linked=yes
  if [ "$linked" = no ]; then
    root=$(git rev-parse --show-toplevel) || die "cannot identify repository root"
    # -z, because Git puts quotes around unusual names otherwise
    files=$(set -o pipefail; git -C "$root" ls-files -z -co -x node_modules | tr '\n\0' '?\n') || die "could not list files in $work"
    if env_files <<< "$files"; then
      die "main checkout holds env files that may be real: use a worktree instead of $work"
    fi
  fi
else
  [ "$mode" = read ] && [ "$work" = "$run" ] || die "cannot identify repository in $work"
  files=$(find "$work" ! -type d) || die "could not list files in $work"
  if env_files <<< "$files"; then die "the run folder holds env files that may be real: remove them"; fi
fi
if [ "$mode" != read ]; then
  [ "$linked" = yes ] || die "not a linked worktree: refusing to write in $work"
  under "$work" "$wthome" || under "$work" "$wtl" || die "not under $wthome: refusing to write in $work"
  case "$(git branch --show-current)" in cx/*) ;; *) die "not on a cx/ branch: refusing to write in $work" ;; esac
  [ "$(basename "$work")" = "$(basename "$run")" ] || die "run folder and worktree are for different tasks: $run, $work"
  [ -z "$(git rev-parse --show-prefix)" ] || die "not a worktree root: $work"
fi
case "$mode" in
  build) limit=5400 effort=${CX_EFFORT:-high} ;;
  read)  limit=1800 effort=${CX_EFFORT:-xhigh}
         case "$name" in review*)
           [ "$(( $(ls "$run"/review*-run.txt 2>/dev/null | wc -l) ))" -lt 4 ] || [ -n "${CX_EXTRA_ROUND:-}" ] ||
             die "4 reviews already ran for this task: stop and take what is unresolved to the user. With their OK, put CX_EXTRA_ROUND=1 in front for one more" ;;
         esac ;;
  fix)   limit=3600 effort=${CX_EFFORT:-high}
         [ -n "$session" ] || die "fix needs the build's session id"
         mine=no
         for f in $(cd "$run" && grep -lsF "\"thread_id\":\"$session\"" *.jsonl); do
           [ "$(cat "$run/${f%.jsonl}-run.txt" 2>/dev/null)" = "build $work" ] && mine=yes
         done
         [ "$mine" = yes ] || die "session $session did not build in this worktree"
         [ "$(( $(cd "$run" && grep -ls '^fix ' ./*-run.txt | wc -l) ))" -lt 3 ] || [ -n "${CX_EXTRA_ROUND:-}" ] ||
           die "3 fix rounds already ran for this task: stop and take what is unresolved to the user. With their OK, put CX_EXTRA_ROUND=1 in front for one more" ;;
  *) die "unknown mode: $mode" ;;
esac
case "$effort" in medium|high|xhigh|max) ;; *) die "unknown effort: $effort" ;; esac
# The provider is set here so that one in the user's own settings can't take over.
model=${CX_MODEL:-gpt-6.3-astra}
set -- exec -m "$model" -c "model_reasoning_effort=$effort" -c model_provider=openai
case "$mode" in
  build) set -- "$@" -s workspace-write ;;
  read)  set -- "$@" --skip-git-repo-check -s read-only ;;
  fix)   set -- "$@" -s workspace-write resume "$session" ;;
esac
signed_in
echo "$mode $work" > "$run/$name-run.txt"
before=$(reading); started=$(date +%s)
rc=0
limited "$limit" "$codex" "$@" --json -o "$run/$name.md" - < "$brief" > "$run/$name.jsonl" 2> "$run/$name-stderr.txt" || rc=$?
echo "$rc" > "$run/$name-exit.txt"
done=no; grep -q '"type":"turn.completed"' "$run/$name.jsonl" && done=yes
[ -s "$run/$name.md" ] || done=no  # no answer, nothing to show
sid=$(grep -o '"thread_id":"[^"]*"' "$run/$name.jsonl" | head -1 | cut -d'"' -f4)
after=$(reading); week="$(used "$before" 10080)->$(used "$after" 10080)"
log="$home/runs-log.csv"
[ -s "$log" ] || echo "date,task,run,mode,effort,model,minutes,exit,finished,week_before,week_after,5h_before,5h_after,session" > "$log"
echo "$(date -u +%Y-%m-%dT%H:%MZ),$(basename "$run" | tr ',' ' '),$name,$mode,$effort,$(tr ',' ' ' <<< "$model"),$(( ($(date +%s) - started + 30) / 60 )),$rc,$done,$(used "$before" 10080),$(used "$after" 10080),$(used "$before" 300),$(used "$after" 300),$sid" >> "$log"
echo "exit=$rc finished=$done effort=$effort session=$sid week=$week"
# Only Codex's own error lines count: its answer may talk about limits too.
if [ "$done" = no ] && { grep -aE '"type":"(error|turn\.failed)"' "$run/$name.jsonl" | grep -qiE 'usage limit|usage_limit' ||
    grep -qiE 'usage limit|usage_limit' "$run/$name-stderr.txt" ||
    { [ "$after" != "$before" ] && grep -q '"rate_limit_reached_type":"' <<< "$after"; }; }; then
  echo "cx: LIMIT REACHED. Stop this step, save progress, start no other Codex run and report to the user. Never assume a reset" >&2; exit 3
fi
[ "$rc" -eq 0 ] && [ "$done" = yes ]
