#!/usr/bin/env bash
# PreToolUse hook for Bash and PowerShell calls. While Codex is stopped (codex-stopped.md exists in the codex-handoff
# folder), it refuses a command that would start Codex: the codex program with anything but a harmless subcommand, or
# cx.sh with anything but check, plans, limits and resume, also from an older copy of the script, through a variable,
# a wrapper such as nohup or timeout, or a nested shell. Exit 2 blocks the call and shows stderr to Claude.
# While Codex is not stopped it decides nothing. While it is stopped, a command that mentions codex or cx and can't be
# read with confidence is refused too (codex-guard.pl does the reading). It reads command text and can't follow aliases, functions or scripts that start Codex themselves:
# cx.sh's own stop check and the skill's rules still apply.
stop="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}/codex-stopped.md"
[ -e "$stop" ] || exit 0
raw=$(cat)
why=$(sed -n 2p "$stop" 2> /dev/null | tr -d '\r')
refuse() { echo "codex-handoff: Codex is stopped${why:+ ($why)}. $1 Start no Codex run, not even a retry. Save progress and report to the user, who decides. After their OK: cx.sh resume." >&2; exit 2; }
if ! command -v perl > /dev/null 2>&1; then
  # Without perl the input can't be decoded. Text that names neither Codex nor the script, and hides nothing in an
  # escape, passes; the rest is refused.
  grep -qiE 'codex|cx|\\u[0-9a-f]{4}' <<< "$raw" || exit 0
  refuse "This command may start Codex and could not be checked, because perl is missing, so it was not run."
fi
here="${BASH_SOURCE[0]%/*}"; [ "$here" != "${BASH_SOURCE[0]}" ] || here=.
verdict=$(perl "$here/codex-guard.pl" <<< "$raw" 2> /dev/null)
case "$verdict" in
  allow) exit 0 ;;
  block) refuse "This command would start Codex, so it was not run." ;;
  *) refuse "This command mentions Codex and the stop check could not tell that it is harmless, so it was not run. If it starts nothing, write it more plainly." ;;
esac
