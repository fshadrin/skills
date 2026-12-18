#!/usr/bin/env bash
# PreToolUse hook for Bash and PowerShell calls. While Codex is stopped (codex-stopped.md exists in the codex-handoff
# folder), it refuses a command that would start Codex: `codex exec`, `codex review`, or a call of cx.sh other than check, plans, limits
# and resume, also from an older copy of the script. Exit 2 blocks the call and shows stderr to Claude. Everything else exits 0: no decision.
# It fails open: if it can't read its input, the call goes ahead, and cx.sh itself still refuses the run.
stop="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}/codex-stopped.md"
[ -e "$stop" ] || exit 0
command -v perl > /dev/null 2>&1 || exit 0
cmd=$(perl -MJSON::PP -e '
  local $/; my $d = eval { JSON::PP->new->utf8->decode(scalar <STDIN>) };
  my $c = (ref $d eq "HASH" && ref $d->{tool_input} eq "HASH") ? $d->{tool_input}{command} : undef;
  $c = "" if !defined $c || ref $c; $c =~ s/\s+/ /g; binmode STDOUT, ":utf8"; print $c;' 2> /dev/null) || exit 0
[ -n "$cmd" ] || exit 0
codex='(^|[^A-Za-z0-9_.-])codex(\.cmd|\.exe|\.ps1)?["'"'"']?( +-[^ ]+( +[^ |;&-][^ |;&]*)?)* +(exec|e|review)( |$)'
script='((ba)?sh +("[^"]*cx\.sh"|'"'"'[^'"'"']*cx\.sh'"'"'|[^ ;&|]*cx\.sh)|\$\{?CX\}?["'"'"']?) +'
# The script's own commands that start nothing are taken out first. What is left of a call to it starts a run, also
# when the command comes from a variable or an array, as in: bash "$CX" "${args[@]}"
rest=$(sed -E "s/$script(check|plans|limits|resume)( |\$|[;&|)])/ /g" <<< "$cmd")
if grep -qE "$codex" <<< "$cmd" || grep -qE "$script[^ ;&|)]" <<< "$rest"; then
  why=$(sed -n 2p "$stop" 2> /dev/null)
  echo "codex-handoff: Codex is stopped${why:+ ($why)}. This command would start Codex, so it was not run. Start no Codex run, not even a retry. Save progress and report to the user, who decides. After their OK: cx.sh resume. If the command only mentions Codex and starts nothing, run it without that text." >&2
  exit 2
fi
exit 0
