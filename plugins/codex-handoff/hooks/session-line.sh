#!/usr/bin/env bash
# SessionStart hook. Prints one line about Codex's limit, which Claude Code adds to the session's context.
# It reads two small files and starts nothing else, so that a session never waits for it: the stop file, and the last
# line of the run log. Silent unless this user has set up codex-handoff (plans.md) or Codex is stopped.
home="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"
cat > /dev/null 2>&1
if [ -e "$home/codex-stopped.md" ]; then
  why=$(sed -n 2p "$home/codex-stopped.md" 2> /dev/null | tr -d '\r')
  carry=; tr -d '\r' < "$home/plans.md" 2> /dev/null | grep -qiE '^codex_out: *carry-on *$' && carry=" plans.md says codex_out: carry-on, so ordinary work that is not in Max quality carries on with Claude alone, marked as not reviewed by Codex."
  echo "codex-handoff: CODEX IS STOPPED${why:+ ($why)}. Start no Codex run until the user says Codex may run again.$carry Big, risky and creative work waits for the user."
elif [ -s "$home/plans.md" ] && [ -s "$home/runs-log.csv" ]; then
  last=$(tail -n 1 "$home/runs-log.csv" | tr -d '\r'); IFS=, read -r date _ _ _ _ _ _ _ _ _ _ week _ <<< "$last"
  case "$week" in *%) echo "codex-handoff: Codex's week was at $week used after the last logged run ($date). cx.sh limits gives the current step before any Codex run." ;; esac
fi
exit 0
