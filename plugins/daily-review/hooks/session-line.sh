#!/usr/bin/env bash
# SessionStart hook. Prints one line, which Claude Code adds to the session's context, and only in a project that
# was set up with dr.sh init: what waits for the user, and how to record a correction or a decision when it happens.
# It reads a few small files and starts nothing else, so that a session never waits for it.
cat > /dev/null 2>&1
root=$(git rev-parse --show-toplevel 2> /dev/null) || root=$(pwd -P)
case "$root" in ?:*) root=$(cd "$root" 2> /dev/null && pwd) ;; esac
D="${DAILY_REVIEW_HOME:-$HOME/daily-review}/${DAILY_REVIEW_PROJECT:-$(basename "$root")}"
[ -f "$D/project-root" ] && [ "$(cat "$D/project-root" 2> /dev/null)" = "$root" ] || exit 0
dr="${BASH_SOURCE[0]%/*}/../skills/daily-review/dr.sh"
count() { n=0; for c in "$D/$1"/*/; do [ -f "$c/change.md" ] && n=$((n + 1)); done; echo "$n"; }
wait=$(count pending); open=$(count open); line="daily-review:"
[ "$wait" = 0 ] || line="$line $wait proposed change(s) wait for the user's yes or no (/daily-review:pending)."
[ "$open" = 0 ] || line="$line $open applied change(s) are not yet proven in effect."
# The report on unused tools covers all projects, so one chat a week is told that it is due, and only after a month.
S="${D%/*}/_shared"; now=$(date -u +%s)
past() { v=$(cat "$S/$1" 2> /dev/null); case "$v" in ''|*[!0-9]*) v=0 ;; esac; [ $(( (now - v) / 86400 )) -ge "$2" ]; }
if past tools-last 30 && past tools-told 7 && mkdir -p "$S" 2> /dev/null && echo "$now" 2> /dev/null > "$S/tools-told"; then
  line="$line The monthly report on unused tools is due: at a good moment, tell the user in one line and offer to run /daily-review:tools. Do not run it unasked."
fi
echo "$line When the user corrects your approach, or you find the working way after a dead end, record it in one line: bash \"$dr\" note \"<what, and why>\". When a decision is made, record it: bash \"$dr\" decision \"<what>\" \"<why>\"."
