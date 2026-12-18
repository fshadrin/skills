#!/usr/bin/env bash
# SessionStart hook. Prints one line about Codex's limit, which Claude Code adds to the session's context: that Codex is
# stopped, or how much was used after the last logged run. It is not the current step: cx.sh limits gives that.
# It reads two small files and starts nothing else, so that a session never waits for it. Silent unless this user has
# set up codex-handoff (plans.md) or Codex is stopped.
home="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"
cat > /dev/null 2>&1
plans=; [ ! -f "$home/plans.md" ] || plans=$(tr -d '\r' < "$home/plans.md" 2> /dev/null)
if [ -e "$home/codex-stopped.md" ]; then
  why=$(sed -n 2p "$home/codex-stopped.md" 2> /dev/null | tr -d '\r')
  # As in cx.sh: carry-on counts only when a codex_out line is there exactly once, however it is written, and that
  # one line says carry-on.
  carry=; if [ "$(grep -ci '^ *codex_out *:' <<< "$plans")" = 1 ] && grep -qE '^codex_out: *[Cc][Aa][Rr][Rr][Yy]-[Oo][Nn] *$' <<< "$plans"; then
    carry=" plans.md says codex_out: carry-on, so ordinary work carries on with Claude alone, marked as not reviewed by Codex."; fi
  echo "codex-handoff: CODEX IS STOPPED${why:+ ($why)}. Start no Codex run until the user says Codex may run again.$carry Big, risky and creative work, and any task in Max quality, waits for the user."
elif [ -n "$plans" ] && [ -s "$home/runs-log.csv" ]; then
  IFS=, read -r date _ _ _ _ _ _ _ _ _ _ week _ five _ <<< "$(tail -n 1 "$home/runs-log.csv" | tr -d '\r')"
  case "$week,$five" in
    *%,*) echo "codex-handoff: Codex's week was at $week used after the last logged run ($date). cx.sh limits gives the current step before any Codex run." ;;
    *,*%) echo "codex-handoff: Codex's 5-hour window was at $five used after the last logged run ($date). cx.sh limits gives the current step before any Codex run." ;;
  esac
fi
exit 0
