#!/usr/bin/env bash
# SessionStart hook. Puts the stand-in codex on PATH (below), and prints one line about Codex's limit, which Claude Code adds to the session's context: that Codex is
# stopped, or how much was used after the last logged run. It is not the current step: cx.sh limits gives that.
# It reads two small files and starts nothing else, so that a session never waits for it. Silent unless this user has
# set up codex-handoff (plans.md) or Codex is stopped.
home="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"
cat > /dev/null 2>&1
# Puts the stand-in codex (hooks/bin) first on PATH for the Bash commands of this session. The stand-in refuses a
# Codex run while Codex is stopped and otherwise hands over to the real codex. Claude Code runs this file's lines
# before each Bash command. PowerShell commands don't get the PATH: codex-guard.sh covers those.
bin="${BASH_SOURCE[0]%/*}/bin"; bin=$(cd "$bin" 2> /dev/null && pwd)
if [ -n "${CLAUDE_ENV_FILE:-}" ] && [ -n "$bin" ] && [ -f "$bin/codex" ]; then
  [ -x "$bin/codex" ] || chmod +x "$bin/codex" 2> /dev/null
  # Claude Code keeps one such file per place in its list of session-start hooks. When that list changes, a resumed
  # session writes to another file, and the old one stays and is still read. So the line also goes into each file
  # beside this one that puts a stand-in on PATH. In each file this version's has to be the last stand-in, not only
  # present: an older version's after it would come first on PATH, and two of the older ones call each other without end.
  # - The line is only ever added, since another hook may be writing there too, and never glued to an unfinished line.
  # - A folder counts only if its codex is a stand-in. Other folders, also ones that are gone, are left alone.
  # - A file that can't be written stays as it is, without a word: an old one can then still come first.
  env=$CLAUDE_ENV_FILE; case "${OSTYPE:-}" in msys*|cygwin*) env=${env//\\//} ;; esac
  case "$env" in */*) dir=${env%/*} ;; *) dir=. ;; esac
  case "$bin" in
    *\'*) ;;  # a folder name with a quote in it is left alone
    *) for f in "$env" "$dir"/sessionstart-hook-*.sh; do
         last=
         [ ! -f "$f" ] || while IFS= read -r d; do
           mark=; { read -r _; read -r mark; } 2> /dev/null < "$d/codex"
           case "$mark" in "# A stand-in for the codex program."*) last=$d ;; esac
         done <<< "$(tr -d '\r' 2> /dev/null < "$f" | sed -n "s|^export PATH='\(/.*\)':\"\$PATH\"\$|\1|p")"
         [ -n "$last" ] || [ "$f" = "$env" ] || continue
         [ "$last" != "$bin" ] || continue
         nl=; [ -z "$(tail -c 1 "$f" 2> /dev/null)" ] || nl=$'\n'
         { printf '%sexport PATH=%s:"$PATH"\n' "$nl" "'$bin'" >> "$f"; } 2> /dev/null
       done ;;
  esac
fi
plans=; [ ! -f "$home/plans.md" ] || plans=$(tr -d '\r' < "$home/plans.md" 2> /dev/null)
if [ -e "$home/codex-stopped.md" ]; then
  why=$(sed -n 2p "$home/codex-stopped.md" 2> /dev/null | tr -d '\r')
  # As in cx.sh: carry-on counts only when a codex_out line is there exactly once, however it is written, and that
  # one line says carry-on.
  carry=; if [ "$(grep -ciE '^[[:space:]]*codex_out[[:space:]]*:' <<< "$plans")" = 1 ] && grep -qE '^codex_out: *[Cc][Aa][Rr][Rr][Yy]-[Oo][Nn] *$' <<< "$plans"; then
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
