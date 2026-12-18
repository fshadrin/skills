#!/usr/bin/env bash
# PreToolUse hook for PowerShell calls only. Bash calls are covered where Codex starts: the session-start hook puts
# hooks/bin first on PATH, and the stand-in codex there refuses a run while Codex is stopped. PowerShell commands on
# Windows don't get that PATH, so this reads the command instead.
# It is a reminder for a session that forgot Codex is stopped, not a lock: it looks for the plain forms (the codex
# program with anything but a harmless subcommand, cx.sh with build, read or fix) and does not try to follow
# variables, nested shells or scripts. cx.sh's own stop check and the skill's rules still apply.
# Exit 2 blocks the call and shows stderr to Claude. While Codex is not stopped it decides nothing.
stop="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}/codex-stopped.md"
[ -e "$stop" ] || exit 0
raw=$(cat)
grep -qiE 'codex|cx' <<< "$raw" || exit 0
command -v perl > /dev/null 2>&1 || exit 0
verdict=$(perl -MJSON::PP -e '
  local $/; my $d = eval { JSON::PP->new->utf8->decode(scalar <STDIN>) }; exit 0 unless ref $d eq "HASH" && ref $d->{tool_input} eq "HASH";
  exit 0 unless ($d->{tool_name} // "") eq "PowerShell";
  my $c = $d->{tool_input}{command}; exit 0 if !defined $c || ref $c;
  my $harmless = qr/^(login|logout|help|mcp|completion|features|--version|-V|--help|-h)$/;
  # The codex program at the start of a command: after the start of the line, a separator, the call operator or a path.
  while ($c =~ /(?:^|[;&|({\n]|\bthen\b)\s*(?:&\s*)?["\x27]?(?:[^\s"\x27;&|]*[\\\/])?codex(?:\.cmd|\.exe|\.ps1)?["\x27]?(?=\s|$)([^;&|\n]*)/gi) {
    my @a = grep { !/^-./ || $_ =~ $harmless } split " ", $1; my $first = @a ? $a[0] : ""; $first =~ s/^["\x27]|["\x27]$//g;
    if ($first !~ $harmless) { print "block"; exit 0; }
  }
  if ($c =~ /cx\.sh["\x27]?\s+["\x27]?(build|read|fix)\b/i) { print "block"; exit 0; }
' <<< "$raw" 2> /dev/null)
[ "$verdict" = block ] || exit 0
why=$(sed -n 2p "$stop" 2> /dev/null | tr -d '\r')
echo "codex-handoff: Codex is stopped${why:+ ($why)}. This command would start Codex, so it was not run. Start no Codex run, not even a retry. Save progress and report to the user, who decides. After their OK: cx.sh resume." >&2
exit 2
