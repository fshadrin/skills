#!/usr/bin/env bash
# SessionStart hook. Prints one line with Codex's usage step, which Claude Code adds to the session's context.
# Silent unless this user has set up codex-handoff (plans.md) or Codex is stopped, so it costs other sessions nothing.
home="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"
[ -s "$home/plans.md" ] || [ -e "$home/codex-stopped.md" ] || exit 0
cx="$(dirname "$0")/../skills/codex-handoff/cx.sh"
[ -f "$cx" ] || exit 0
cat > /dev/null 2>&1
line=$(bash "$cx" limits 2> /dev/null < /dev/null | tail -n 1)
[ -z "$line" ] || echo "codex-handoff: ${line#cx: } (from Codex's last saved usage record; the codex-handoff skill says what each step means)"
exit 0
