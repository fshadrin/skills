#!/usr/bin/env bash
# Run Codex once and keep its files together. Windows (Git Bash), macOS and Linux.
# Needs Git, Codex and perl with its JSON::PP module (part of Git for Windows, macOS and most Linux systems).
# Usage: cx.sh check
#        cx.sh plans    (the subscriptions and modes the user saved in plans.md; needs neither Git nor Codex)
#        cx.sh limits   (how much of the ChatGPT plan Codex has used, and how careful to be with it)
#        cx.sh may-start <percent>   (0 yes, 1 no, 2 bad call or missing Codex)
# CX_UNTIL=1..85 checks the same threshold before read, build or fix. Exit 5 refuses the start without using the name.
#        cx.sh announced ["YYYY-MM-DD HH:MM" <https link>|none]   (latest promised reset, UTC; no arguments shows it)
#        cx.sh claude-week [<percent used> "YYYY-MM-DD HH:MM"|none]   (Claude's week and reset, UTC; no arguments shows it)
#        cx.sh resume   (lets Codex run again after a reached limit; only after the user's OK)
#        cx.sh account [main|backup|auto]   (which ChatGPT account runs use, where plans.md names a second one; changing it is only for after the user's OK)
#        cx.sh findings <run-folder> <review run's name> <findings made> <findings confirmed>   (what a review was worth, kept in review-results.csv)
#        cx.sh piece start <run-folder>   (a task begins: keeps the time and which Claude session works on it)
#        cx.sh piece done <run-folder> <builder> <reviewer> <findings made|n/a> <confirmed|n/a> <repairs> <handed over: yes|no> [batch]   (one line in pieces.csv: who built and reviewed, time, and what both models used)
#        cx.sh restart-check [hours]   (looks for Codex runs a restart could interrupt. Starts nothing)
#        cx.sh set budget|lead <mode>   (saves one mode in plans.md, for every project; only when the user chose it)
#        cx.sh panel   (what the control panel shows, as lines of tab-separated values. Changes nothing)
#        [CX_EFFORT=medium|high|xhigh|max] [CX_MODEL=name] [CX_ROUNDS=1|2|3] [CX_EXTRA_ROUND=<this run's name>] [CX_LOW_OK=<the task's run folder name>] [CX_BUDGET=<mode>] [CX_LEAD=<mode>] cx.sh build|read|fix <run-folder> <name> <work-folder> [session-id, for fix]
# Run folders live in ~/codex-handoff/runs and worktrees in ~/codex-handoff/worktrees.
# CODEX_HANDOFF_HOME moves the whole folder; CODEX_HANDOFF_WORKTREES moves only the worktrees. Both must be full paths.
# Reads <run-folder>/<name>-brief.md. A build or fix brief has a line "Answer each: 1-9, C1-C4" that names every numbered
# point (or "Answer each: none"). Codex is told to answer each one in a fixed form, and the script says which have no
# answer, aren't done or name no check. After a fix it also names the changed files that no answer names, and keeps the
# round's own diff in <name>-changes.diff. <name>-prompt.md is what Codex was given: the brief and the form.
# Writes <name>-run.txt (mode and work folder), <name>.md (the answer), <name>.jsonl, <name>-stderr.txt, <name>-exit.txt.
# Adds one line per run to runs-log.csv in the codex-handoff folder, with the tokens the run used where Codex's
# session file gives them.
# Exit 3 means this run did not succeed and Codex is stopped: its usage limit was reached, and codex-stopped.md blocks
# every run until "cx.sh resume" (if that file can't be written, the script says so and nothing blocks the next run). A run that finished its work as the limit was reached exits 0 and prints CODEX IS STOPPED.
# With a second account (codex_backup in plans.md), a run cut off by one account's limit goes on with the other one,
# in the same conversation where that works. Exit 4 means it could not go on by itself although the other account has
# room: the last lines say why, and the run is started again under a new name.
# CX_LOW_OK: at 85% or more used, a run starts only with the user's OK for that task. CX_BUDGET and CX_LEAD name the
# modes this task really runs in, for the log, when they differ from plans.md.
# CX_PIN=1 hides the newer plugin notice for read, build, fix and limits. The current call always uses this script.
set -u
die() { echo "cx: $*" >&2; exit 2; }
threshold=
set_threshold() {
  case "$1" in [1-9]|[1-7][0-9]|8[0-5]) threshold=$1 ;; *) die "expected a whole percent from 1 to 85" ;; esac
}
case "${1:-}" in
  may-start) [ "$#" = 2 ] || die "usage: cx.sh may-start <percent>"; set_threshold "$2" ;;
  read|build|fix)
    if [ "${CX_UNTIL+set}" ]; then
      [ -z "${CX_LOW_OK+set}" ] || die "CX_LOW_OK and CX_UNTIL cannot be used together"
      set_threshold "$CX_UNTIL"
    fi ;;
esac
# Only a fix takes a session. Reject stray arguments before any setup or sign-in.
case "${1:-}" in
  build|read) [ "$#" -eq 4 ] || die "usage: cx.sh $1 <run-folder> <name> <work-folder>" ;;
  fix)
    if [ "$#" -ne 5 ] || [ -z "${5:-}" ]; then
      [ -n "${5:-}" ] || echo "cx: fix needs the build's session id" >&2
      die "usage: cx.sh fix <run-folder> <name> <work-folder> <session-id>"
    fi ;;
esac
if (pwd -W) >/dev/null 2>&1; then  # Git Bash on Windows: C:/... paths, where upper and lower case are the same
  here() { pwd -W; }; norm() { tr 'A-Z' 'a-z'; }; spelled() { cygpath -m "$1"; }
else here() { pwd -P; }; norm() { cat; }; spelled() { echo "$1"; }; fi
# Check once, before any launches or account changes. Only an installed copy has version folders beside it.
skill_dir=$(dirname "$0")
newer_plugin() (
  local dir
  dir=$(CDPATH= cd -P -- "$skill_dir" && here) || return
  # Keep Windows case matching local to this check and preserve the spelling of the path we print.
  case "$dir" in [A-Za-z]:/*|//*) shopt -s nocasematch ;; esac
  case "$0" in cx.sh|*/cx.sh|*\\cx.sh) ;; *) return ;; esac
  case "$dir" in */codex-handoff/[0-9]*/skills/codex-handoff) ;; *) return ;; esac
  perl -MJSON::PP -e '
    use strict;
    my $number = qr/[0-9]+\.[0-9]+\.[0-9]+/;
    my ($cache, $running) = $ARGV[0] =~ m{\A([^\r\n]*/codex-handoff)/($number)/skills/codex-handoff\z}i or exit;
    my $script = "skills/codex-handoff/cx.sh";
    # Compare decimal digits directly. The version module caps each component at 2147483647.
    sub newer {
      my @left = split /\./, $_[0];
      my @right = split /\./, $_[1];
      for my $i (0..2) {
        my ($x, $y) = ($left[$i], $right[$i]);
        s/\A0+// for $x, $y;
        my $order = length($x) <=> length($y) || $x cmp $y;
        return $order > 0 if $order;
      }
      return 0;
    }
    sub installed {
      my ($dir, $v) = @_;
      my $file = "$dir/.claude-plugin/plugin.json";
      return unless !-l $dir && -f "$dir/$script" && -r _ && -s _ && -f $file;
      open my $f, "<", $file or return;
      local $/;
      my $plugin = eval { decode_json(scalar <$f>) };
      return ref $plugin eq "HASH" && $plugin->{version} eq $v;
    }
    installed("$cache/$running", $running) or exit;
    opendir my $dh, $cache or exit;
    my $best = $running;
    while (my $v = readdir $dh) {
      next unless $v =~ /\A$number\z/ && newer($v, $best);
      $best = $v if installed("$cache/$v", $v);
    }
    print qq(cx: running codex-handoff $running. Newer version $best installed. For the next call use "$cache/$best/$script"\n) if $best ne $running;
  ' "$dir"
)
case "${1:-}" in read|build|fix|limits) [ "${CX_PIN:-}" = 1 ] || newer_plugin >&2 2>/dev/null || : ;; esac
# The real path of a folder. In Git Bash, cd -P does not always follow a Windows junction, and Codex refuses to
# write through one, so ask realpath or readlink first and fall back to cd -P.
real() {
  local r
  r=$(realpath "$1" 2>/dev/null) || r=$(readlink -f "$1" 2>/dev/null) || r=
  [ -n "$r" ] && [ -d "$r" ] || r=$1
  (cd -P "$r" 2>/dev/null && here)
}
# True if $1 is inside $2. A folder reached through a link (a Windows junction, even to another drive) can be
# reported by its own path or by the link's, so callers check both.
under() { case "$(norm <<< "$1")" in "$(norm <<< "$2")"/*) return 0 ;; esac; return 1; }
# Apps started from the desktop often miss these folders, where the Codex installers put it.
PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$HOME/AppData/Local/Programs/OpenAI/Codex/bin:$HOME/AppData/Roaming/npm"
# A new Mac has a git command that only offers to install the real one, so run it.
case "${1:-}" in plans|limits|announced|claude-week|resume|restart-check|findings|piece|account|panel|set) ;; *)
  [ "${1:-}" = may-start ] || git --version >/dev/null 2>&1 || die "Git is not installed, or its installation is not finished"
  codex=$(command -v codex.exe || command -v codex.cmd || command -v codex) || die "Codex is not installed" ;;
esac
H=${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}; WT=${CODEX_HANDOFF_WORKTREES:-}
for d in "$H" ${WT:+"$WT"}; do case "$d" in /*|[A-Za-z]:[/\\]*) ;; *) die "CODEX_HANDOFF_HOME and CODEX_HANDOFF_WORKTREES must be full paths: $d" ;; esac; done
# set needs only plans.md. Check the whole argument before preparing any files or folders.
if [ "${1:-}" = set ]; then
  [ $# -eq 3 ] || die "usage: cx.sh set budget|lead <mode>"
  case "$2" in budget) known="Codex-first|Claude-first|Best value|Two lanes|Max quality" ;; lead) known="Auto|Supervisor|Planner|Lead" ;; *) die "usage: cx.sh set budget|lead <mode>" ;; esac
  # Even with -F, grep treats a newline as the start of another pattern.
  case "$3" in *$'\n'*|*$'\r'*) die "$2 must be one of: $known" ;; esac
  value=$(tr '|' '\n' <<< "$known" | LC_ALL=C grep -ixF -- "$3") || die "$2 must be one of: $known"
  file="$H/plans.md"
  [ -s "$file" ] || die "plans.md is not set up yet. Run cx.sh plans"
  # Keep the exact original for the final comparison. The dot protects trailing newlines.
  original=$(cat "$file" && printf .) || die "cannot read $file"
  original=${original%.}
  text=${original%$'\n'}  # the here-strings below supply one final newline
  key="^[[:space:]]*$2[[:space:]]*:"
  # Match plan's removal of every CR, even inside a key. Two matches give two line numbers.
  set -o pipefail
  row=$(tr -d '\r' <<< "$text" | grep -inE "$key" | cut -d: -f1) || row=
  case "$row" in ''|*[!0-9]*) die "plans.md must have one '$2:' line. Run cx.sh plans" ;; esac
  tmp=$(mktemp "$file.new.XXXXXX") || die "cannot write $file"
  trap 'rm -f "$tmp"' EXIT
  # Independently check every line of the replacement against the same snapshot.
  awk -v row="$row" -v line="$2: $value" '
    { sub(/\r$/, ""); if (NR == row) $0 = line; print }
  ' <<< "$text" > "$tmp" &&
    sed -e $'s/\r$//' -e "${row}s/.*/$2: $value/" <<< "$text" | cmp -s - "$tmp" || die "cannot write $file"
  printf '%s' "$original" | cmp -s - "$file" || die "plans.md changed, try again"
  mv -f "$tmp" "$file" || die "cannot write $file"
  echo "cx: saved in $file: $2: $value"; exit 0
fi
mkdir -p "$H/runs" || die "cannot create $H/runs"
home=$(cd "$H" && here) || die "cannot open $H"
# Resolve the worktrees folder from the resolved home, so a link to the home folder (a Windows junction) works as in 1.2.0.
WT=${WT:-$home/worktrees}; mkdir -p "$WT" || die "cannot create $WT"
wthome=$(cd "$WT" && here) || die "cannot open $WT"
homel=$(spelled "$H"); wtl=$(spelled "${CODEX_HANDOFF_WORKTREES:-$H/worktrees}")  # the same folders as spelled, links not followed
# The server can leave helpers running even after a successful reply. Own its
# process group so we can clean it up on normal exit as well as on timeout.
# On Windows a server behind codex.cmd is not in that group. It ends when its input closes, which the same exit does.
perl_limited() {
  perl -e 'my ($cleanup, $t) = splice @ARGV, 0, 2;
    my $p = fork; defined $p or die "cx: cannot fork for the time limit: $!\n";
    if (!$p) { setpgrp(0, 0) or exit 127; exec @ARGV or exit 127 }
    $SIG{ALRM} = sub { kill "TERM", -$p; sleep 5; kill "KILL", -$p; exit 124 };
    alarm $t; waitpid $p, 0; my $rc = $?; alarm 0;
    kill "KILL", -$p if $cleanup;
    exit($rc & 127 ? 128 + ($rc & 127) : $rc >> 8)' "$@"
}
if timeout --version 2>/dev/null | grep -q GNU; then limited() { timeout --kill-after=5 "$@"; }
elif command -v perl >/dev/null; then limited() { perl_limited 0 "$@"; }
else die "no way to set a time limit: install GNU timeout or perl"; fi
# Runs must use the ChatGPT plan. An API key is billed per use, and these variables would override the sign-in or the address.
unset CODEX_API_KEY OPENAI_API_KEY OPENAI_BASE_URL
check_address() {
  for config in "${CODEX_HOME:-$HOME/.codex}/config.toml" /etc/codex/config.toml "${PROGRAMDATA:-/none}/OpenAI/Codex/config.toml"; do
    if [ -f "$config" ] && grep -qE '^[^#]*(openai|chatgpt)_base_url' "$config"; then
      die "settings problem: $config sends Codex to another address (a base_url line), so runs may not use the ChatGPT plan"
    fi
  done
}
signed_in() {
  check_address
  # Never print the status itself: it can show part of a key.
  if [ "$#" = 0 ]; then
    status=$(limited 60 "$codex" login status 2>&1 </dev/null); rc=$?
  else
    # The reader belongs to the timed group. A Windows wrapper can otherwise
    # keep the command substitution open through an inherited output handle.
    status=$(limited "$1" bash -c '"$1" login status 2>&1 | cat; exit "${PIPESTATUS[0]}"' _ "$codex" </dev/null); rc=$?
  fi
  case "$status" in
    *[Nn]"ot logged in"*) die "sign-in problem: Codex is not signed in ($codex)" ;;
    *"using ChatGPT"*) [ "$rc" -eq 0 ] && return ;;
    *"API key"*|*"access token"*) die "sign-in problem: Codex is signed in another way than with ChatGPT, so runs could be billed per use" ;;
  esac
  die "sign-in problem: could not tell whether Codex is signed in (exit $rc). Don't sign in again before finding out why"
}
sessions="${CODEX_HOME:-$HOME/.codex}/sessions"; stopfile="$home/codex-stopped.md"; now=$(date +%s); nl=$'\n'
# One value from the user's plans.md.
plan() { [ -f "$home/plans.md" ] && tr -d '\r' < "$home/plans.md" | sed -n "s/^$1: *//p" | sed 's/ *$//'; }
# Two accounts: plans.md can name a second ChatGPT account of the user's own, signed in to a Codex folder of its own
# (codex_backup: <full path>). codex_first says which one runs use first: main (also without the line) or backup. When
# the limit of one is reached, runs use the other, and they return once the first has room again. Codex keeps its
# sign-in, settings and session files in the folder CODEX_HOME names, so a run gets its account's folder that way.
# codex-out-<account>.txt says that an account was found to be out; codex-account.txt holds the user's own choice.
had_home=${CODEX_HOME+yes}; main_home=${CODEX_HOME:-$HOME/.codex}; backup=$(plan codex_backup | head -n 1); acct=main; switched=; two=no; rec=; step=; report=
# Why the backup account can't be used, or nothing when it can.
backup_why() {
  [ -n "$backup" ] || { echo "plans.md has no codex_backup line"; return; }
  case "$backup" in /*|[A-Za-z]:[/\\]*) ;; *) echo "codex_backup must be a full path: $backup"; return ;; esac
  [ -d "$backup" ] || { echo "the codex_backup folder does not exist: $backup"; return; }
  a=$(cd "$backup" 2>/dev/null && here | norm); b=$(cd "$main_home" 2>/dev/null && here | norm)
  [ -n "$a" ] || { echo "the codex_backup folder can't be opened: $backup"; return; }
  [ "$a" != "$b" ] || { echo "codex_backup is the main account's own Codex folder"; return; }
  # The same sign-in file in both folders is one account, not two. The file is only compared, never shown.
  if [ -s "$backup/auth.json" ] && [ -s "$main_home/auth.json" ] && cmp -s "$backup/auth.json" "$main_home/auth.json"; then echo "codex_backup holds the same sign-in as the main account"; fi
}
use() {
  acct=$1
  if [ "$1" = backup ]; then CODEX_HOME=$(cd "$backup" && here); export CODEX_HOME
  elif [ -n "$had_home" ]; then CODEX_HOME=$main_home; export CODEX_HOME
  else unset CODEX_HOME; fi
  sessions="${CODEX_HOME:-$HOME/.codex}/sessions"
}
other() { [ "$1" = main ] && echo backup || echo main; }
home_of() { [ "$1" = main ] && echo "$main_home" || (cd "$backup" && here); }
pref=main
if [ -n "$backup" ]; then
  why=$(backup_why)
  if [ -z "$why" ]; then
    two=yes; pref=$(tr -d '\r\n' 2>/dev/null < "$home/codex-account.txt")
    case "$pref" in main|backup) ;; *) pref=$(plan codex_first | head -n 1 | tr 'A-Z' 'a-z'); [ "$pref" = backup ] || pref=main ;; esac
    use "$pref"
  else case "${1:-}" in build|read|fix|limits) echo "cx: the second account can't be used: $why. Runs use the main account only. Tell the user" >&2 ;; esac; fi
fi
# The answer form. form ids <brief>: the points its "Answer each:" line names, one line, or "none", or nothing without
# such a line; fails with the reason when the line can't be read. form text <mode> <points>: what Codex is told.
# form check <mode> <points> <answer> <changed files>: "<answered well>/<all>", then what to look at.
form() { perl -e '
  use strict; my $cmd = shift;
  sub lines { my $f = shift; open(my $h, "<", $f) or return (); my @l = <$h>; s/[\r\n]+$// for @l; return @l; }
  my %good = (build => "done", fix => "fixed", read => "ok");
  my %rest = (build => ["not done", "not checked"], fix => ["skipped", "not checked"], read => ["problem", "not checked"]);
  if ($cmd eq "paths") {
    my @named = map { /^\s*May change:\s*(.*)$/ ? $1 : () } lines(shift);
    exit 0 unless @named;
    if (@named > 1) { print "the brief has more than one \"May change:\" line"; exit 1 }
    my @paths = split /,/, $named[0], -1;
    if (!@paths) { print "the \"May change:\" line is empty"; exit 1 }
    for (@paths) {
      s/^\s+|\s+$//g;
      if (!length) { print "empty path in \"May change:\""; exit 1 }
      if (m{^(?:[A-Za-z]:|[/\\])}) { print "\"May change:\" paths must be relative to the project: $_"; exit 1 }
      if (/\.\./) { print "a \"May change:\" path may not contain .. : $_"; exit 1 }
      s{\\}{/}g if $^O eq "msys" || $^O eq "cygwin";
      s{(?:^|/)\K(?:\./|/)+}{}g;
      $_ = "./" unless length;
    }
    print join("\n", @paths); exit 0;
  }
  if ($cmd eq "ids") {
    my @named = map { /^[\s>*_-]*answer each[*_]*\s*:[*_]*\s*(.*?)[\s*_.]*$/i ? $1 : () } lines(shift);
    exit 0 unless @named;
    if (@named > 1) { print "the brief has more than one \"Answer each:\" line: put all points in one"; exit 1 }
    my $v = $named[0]; $v =~ s/\xe2\x80[\x92-\x94]/-/g; $v =~ s/`//g;
    if (lc $v eq "none") { print "none"; exit 0 }
    my (@ids, %seen);
    for my $p (split /\s*(?:,|;|\band\b)\s*/, $v) {
      next if $p eq "";
      my @x;
      if ($p =~ /^([A-Za-z0-9.]*?)(\d+)\s*(?:-|to)\s*([A-Za-z0-9.]*?)(\d+)$/ && ($3 eq "" || lc $3 eq lc $1) && $2 <= $4 && $4 - $2 < 100) { @x = map { "$1$_" } $2 .. $4 }
      elsif ($p =~ /^([A-Z])\s*(?:-|to)\s*([A-Z])$/ && $1 le $2) { @x = $1 .. $2 }
      elsif ($p =~ /^[A-Za-z0-9.]+$/ && $p =~ /\d|^[A-Za-z]$/) { @x = ($p) }
      else { print "the \"Answer each:\" line may only name points, such as \"1-9, C1-C4\", or \"none\". Not understood: $p"; exit 1 }
      for (@x) { push @ids, $_ unless $seen{lc $_}++ }
    }
    if (!@ids || @ids > 100) { print "the \"Answer each:\" line must name 1 to 100 points"; exit 1 }
    print join(" ", @ids); exit 0;
  }
  my ($mode, $points) = (shift, shift); my @ids = split / /, $points;
  if ($cmd eq "text") {
    my $say = join ", ", $good{$mode}, @{$rest{$mode}};
    print "\n\n---\n\n**The end of your answer has a fixed form, which a program reads.** After everything else, write the line ANSWERS and then one line for each of these points, in this order: ", join(", ", @ids), ".\n\n";
    print "    ANSWERS\n    <point> | <one of: $say> | <files, separated by commas> | <what was run or looked at to see it, with its result; or the reason>\n\n";
    if ($mode eq "read") { print "`ok` only for what you saw to be right yourself, `problem` where something is wrong (name the finding), `not checked` with the reason. Name the files you looked at. A verdict line, if one is asked for, still comes last.\n" }
    else {
      print "Before you write them, go back to each point in the brief and look at your own change again. `$good{$mode}` is only for a point that is complete and that you saw work; `not checked` is for one that is written but that you could not see work. An honest `$rest{$mode}[0]` or `not checked` is worth more than a wrong `$good{$mode}`. Give the files with their path from the top of the repository.\n";
      if ($mode eq "fix") {
        print "\n**A finding can be wrong.** If one is, or if its repair would break something the task asks for, leave the code as it is and answer `skipped` with the evidence. Skipping because it is hard is `not checked` or a question, never `skipped`.\n";
        print "\n**Change nothing that no finding needs.** Every file you change stands in the line of the finding it belongs to, tests too. If a file had to change for another reason, add a line `other | changed | <files> | <why>` after the points. The program compares these lines with what really changed.\n";
      }
    }
    exit 0;
  }
  my ($answer, $changes) = @ARGV; my @l = lines($answer); my $from = 0;
  for my $i (0 .. $#l) { $from = $i + 1 if $l[$i] =~ /^[\s#>*_`]*ANSWERS[\s*_`:]*$/ }
  my (%a, %twice, @files); my %known = map { lc $_ => 1 } @ids;
  sub has_reason {
    my $why = shift;
    return utf8::decode($why) && $why =~ /[\p{L}\p{N}]/ && $why !~ m{^\W*(?:n/?a|none)\W*$}i;
  }
  for (@l[$from .. $#l]) {
    s/^[\s>]*(?:[-*]\s+)?\|?\s*//; next unless /\|/;
    my ($id, $st, $f, $why) = split /\|/, $_, 4;
    next unless defined $st; $why = "" unless defined $why; $f = "" unless defined $f;
    $why =~ s/[\s|]+$//; # remove the table edge before stripping Markdown
    for ($id, $st, $why) { s/^[\s*_`]+|[\s*_`]+$//g } # keep wildcards in file names
    $id = lc $id; $id =~ s/^(?:point\s+|#)//; $id =~ s/[.:)*_`]+$//;
    if ($id eq "other") { push @files, $f if lc $st eq "changed" && $f =~ /\S/ && has_reason($why); next }
    next unless $known{$id};
    $twice{$id} = 1 if $a{$id}; $a{$id} = [lc $st, $f, $why];
  }
  my (@none, @odd, @bare, %is); my $well = 0;
  for my $id (@ids) {
    my $x = $a{lc $id}; if (!$x) { push @none, $id; next }
    my ($st, $f, $why) = @$x;
    if ($twice{lc $id} || !grep { $_ eq $st } $good{$mode}, @{$rest{$mode}}) { push @odd, $id; next }
    if (!has_reason($why)) { push @bare, $id; next }
    push @files, $f unless $st eq "skipped"; # a skipped finding explains no change
    if ($st eq $good{$mode}) { $well++ }
    else { push @{$is{$st}}, $id }
  }
  print "$well/", scalar @ids, "\n";
  my @say; push @say, "no answer: " . join(", ", @none) if @none;
  for (@{$rest{$mode}}) { push @say, "$_: " . join(", ", @{$is{$_}}) if $is{$_} }
  push @say, "answered without a check or a reason: " . join(", ", @bare) if @bare;
  push @say, "answered twice or in another form: " . join(", ", @odd) if @odd;
  print "cx: answers: $well of ", scalar @ids, " points $good{$mode}", (@say ? ". LOOK AT THESE FIRST, before any review: " . join("; ", @say) : ", each with a check named. That is a claim, not evidence"), "\n";
  if ($mode eq "fix" && -e $changes) {
    my @c = grep { length } lines($changes); my %named = map { $_ => 0 } @c;
    s/^\s*(\*\*|`)((?:(?!\1).)+)\1\s*$/$2/ for @files; # one wrapper around a whole list
    for my $t (map { s/\[[^\]]*\]\(<?([^)>]*)>?\)/$1/g; split /[,;]|<br>/ } @files) {
      $t =~ s/^[\s(]+|[\s)]+$//g;
      # Padding and line numbers can be inside or outside each Markdown wrapper.
      while (!exists $named{$t}) {
        last unless $t =~ s/^(\*\*|_|`)(.+)\1$/$2/ || $t =~ s/(?::\d+(?:-\d+)?)+$//;
        $t =~ s/^\s+|\s+$//g;
      }
      $t =~ s/\s+\([^)]*\)$//; $t =~ s{\\}{/}g; $t =~ s{^\./}{}; next if $t eq "";
      # Prefer the literal spelling. Only an explicit wildcard can explain multiple files.
      if (exists $named{$t}) { $named{$t} = 1; next }
      my $re = join "[^/]*", map { quotemeta } split /\*/, $t, -1;
      my @match = grep { /^$re$/i } @c;
      # A shortened path counts only when it can mean one changed file; a full path may have the folder in front.
      @match = grep { m{/$re$}i || lc(substr($t, -length("/$_"))) eq lc "/$_" } @c unless @match;
      # A full path may break a tie only between case variants of the same repository path.
      if (@match > 1 && $t !~ /\*/) {
        next if grep { lc $_ ne lc $match[0] } @match;
        @match = grep { substr($t, -length("/$_")) eq "/$_" } @match;
      }
      if (@match == 1 || $t =~ /\*/) { $named{$_} = 1 for @match }
    }
    my @un = grep { !$named{$_} } @c;
    if (@un) { my $more = @un > 20 ? " and " . (@un - 20) . " more" : ""; splice @un, 20 if @un > 20;
      print "cx: CHANGED, BUT NO ANSWER NAMES IT: ", join(", ", @un), "$more. Read these in the round\x27s diff: keep only what a finding needs\n" }
    elsif (@c) { print "cx: every file this round changed is named by an answer (", scalar @c, ")\n" }
    else { print "cx: this round changed no file\n" }
  }' "$@"; }
# Codex's files are JSON, so they are read with a JSON parser (perl's JSON::PP), never by matching text: a tool's
# output or a conversation can hold the same words. js reading: the newest usage record, by its own time, among the
# files named on standard input, as "<time> <the fields below>". js events <file>: a run's own events, one per line.
# UTC seconds are fixed width. Remove insignificant fractional zeros so .1 and .100
# compare equal, without rounding away any of the smaller fractions.
time_key='sub time_key {
  my $t = shift; $t =~ s/Z$//;
  if ($t =~ /\./) { $t =~ s/0+$//; $t =~ s/\.$//; }
  return $t;
}'
js() { perl -MJSON::PP -e "$time_key"'
  my $cmd = shift; my $js = JSON::PP->new->utf8; binmode STDOUT, ":utf8";
  sub num { my $v = shift; return (defined $v && !ref $v && $v =~ /^-?[0-9]+(\.[0-9]+)?$/) ? $v : "null"; }
  sub str { my $v = shift; return "null" unless defined $v && !ref $v; $v =~ s/[^A-Za-z0-9_.-]//g; return qq("$v"); }
  sub bool { my $v = shift; return "null" unless defined $v; return $v ? "true" : "false"; }
  sub win { my $w = shift; return "null" unless ref $w eq "HASH";
    return sprintf(q({"used_percent":%s,"window_minutes":%s,"resets_at":%s}), num($w->{used_percent}), num($w->{window_minutes}), num($w->{resets_at})); }
  # Keep the same small window format for both sources. A null window is absent,
  # but a reported window with a missing field must never disappear from the check.
  sub checked {
    my ($r, $own, $live) = @_;
    my ($hit, $spent, $ok) = $live ? @$r{qw(rateLimitReachedType spendControlReached ordinaryUsageAllowed)}
                                  : @$r{qw(rate_limit_reached_type spend_control_reached ordinary_usage_allowed)};
    my $stop = defined $hit || $spent || (defined $ok && !$ok);
    # Codex writes null for a stop that its server did not report. That is no stop, and the percentages still count.
    my $bad = grep { defined $_ && !JSON::PP::is_bool($_) } $spent, $ok;
    my @windows;
    if ($own) {
      for my $key (qw(primary secondary)) {
        my $w = $r->{$key}; next unless defined $w;
        if (ref $w ne "HASH") { $bad = 1; next; }
        my ($u, $m, $t) = $live ? @$w{qw(usedPercent windowDurationMins resetsAt)} : @$w{qw(used_percent window_minutes resets_at)};
        # Check JSON types before coercing to numbers. Only percentages can be fractional.
        my $values = $js->encode([$u,$m,$t]);
        $bad = 1 unless $values =~ /^\[\d+(?:\.\d+)?,[1-9]\d{0,8},[1-9]\d{0,11}\]$/ && $u <= 100;
        push @windows, qq("$key":) . win({used_percent=>$u,window_minutes=>$m,resets_at=>$t});
      }
    }
    return ($bad ? "unknown" : $stop ? "limit" : "ok", join(",", @windows));
  }
  if ($cmd eq "live") {
    my $d = eval { $js->decode(scalar <STDIN>) }; exit unless ref $d eq "HASH";
    if (ref $d->{error} eq "HASH" && $d->{error}{code} eq "-32600") { print "sign-in\n"; exit; }
    my $r = $d->{result}; exit unless ref $r eq "HASH" && !exists $d->{error};
    my $map = $r->{rateLimitsByLimitId} // {};
    my ($status) = checked($r, 0, 1);
    if (ref $map ne "HASH") { $status = "unknown"; $map = {}; }
    my @views;
    my $account = $r->{accountId};
    # As in reading, only codex (or the unnamed legacy view) supplies usage.
    # A workspace stop still counts wherever it is reported.
    for my $key (undef, keys %$map) {
      my $b = defined $key ? $map->{$key} : $r->{rateLimits};
      next if !defined $key && !defined $b;
      if (ref $b ne "HASH") { $status = "unknown"; next; }
      my $id = $b->{limitId} // $key // "codex";
      $status = "unknown" if defined $key && $key ne $id && ($key eq "codex" || $id eq "codex");
      my ($state, $view) = checked($b, $id eq "codex", 1);
      $status = $state if $state ne "ok" && $status eq "ok";
      next unless $id eq "codex";
      if (defined $b->{accountId}) {
        $account //= $b->{accountId};
        $status = "unknown" if ref $account || $account ne $b->{accountId};
      }
      push @views, $view;
    }
    if (@views > 1 && $views[0] ne $views[1]) { $status = "unknown"; }
    elsif (@views > 1) { pop @views; }
    print "$status @views\n";
  } elsif ($cmd eq "reading") {
    my $mode = shift // "";
    my ($bt, $best, $shown, $worst, @unread) = ("", "", "", -1);
    # One line of a session file: if it is a usage record at least as new as the best so far, it becomes the best.
    my $take = sub {
      my $d = eval { $js->decode($_[0]) }; return unless ref $d eq "HASH" && !ref $d->{type} && ($d->{type} // "") eq "event_msg";
      my $p = $d->{payload}; return unless ref $p eq "HASH" && !ref $p->{type} && ($p->{type} // "") eq "token_count";
      my $r = $p->{rate_limits}; return unless ref $r eq "HASH";
      # The bucket of Codex itself is named codex or has no name. Another bucket counts only for what it says about
      # the whole workspace: a reached limit or spend cap. Its own percentages are not those of Codex.
      my $own = !defined $r->{limit_id} || $r->{limit_id} eq "codex";
      my $denied = $mode && JSON::PP::is_bool($r->{ordinary_usage_allowed}) && !$r->{ordinary_usage_allowed};
      my $stop = defined $r->{rate_limit_reached_type} || $r->{spend_control_reached} || $denied;
      # A strict answer also needs every other bucket to be readable: a stop may hide in a malformed field.
      return unless $own || $stop || ($mode eq "strict" && (checked($r, 0, 0))[0] ne "ok");
      my $t = $d->{timestamp}; return unless defined $t && !ref $t && $t =~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z?$/;
      my $k = time_key($t);
      return if $k lt $bt;
      if ($mode eq "strict") {
        my ($state, $view) = checked($r, $own, 0);
        # At a tie the highest short percentage can hide a different weekly reading.
        if ($k eq $bt && ($shown ne $state || $best ne "[$view]")) { $shown = "unknown"; return; }
        $bt = $k; $shown = $state; $best = "[$view]"; return;
      }
      # Two records with the same time: the one that says more is used wins, and a reached limit or spend cap above
      # all, so the answer does not depend on the order of files and lines.
      my $bad = $stop ? 1000 : -1;
      if ($own) { for my $w ($r->{primary}, $r->{secondary}) { my $u = ref $w eq "HASH" ? num($w->{used_percent}) : "null"; $bad = $u if $u ne "null" && $u > $bad; } }
      return if $k eq $bt && $bad <= $worst;
      my $c = ref $r->{credits} eq "HASH" ? $r->{credits} : {};
      $bt = $k; $shown = $t; $worst = $bad; $best = sprintf(q("rate_limits":{"primary":%s,"secondary":%s,"credits":{"has_credits":%s,"unlimited":%s},"plan_type":%s,"rate_limit_reached_type":%s,"spend_control_reached":%s}),
        $own ? win($r->{primary}) : "null", $own ? win($r->{secondary}) : "null", bool($c->{has_credits}), bool($c->{unlimited}), str($r->{plan_type}), str($r->{rate_limit_reached_type}), bool($r->{spend_control_reached}));
      $best .= q(,"ordinary_usage_allowed":false) if $denied;
    };
    # Reads lines from here to the end of the file and hands over the usage records. Returns the latest time written in
    # any of those lines, or nothing when there is none. Decoding every record took many seconds with hundreds of long
    # sessions, and only the newest is used. So each line that can be a usage record first gets the latest time written
    # anywhere in it, which its own time cannot exceed, and lines are decoded newest first. A line is skipped only when
    # that time is a whole second older than the best record found so far, in this file or an earlier one, so the result
    # is the same as decoding every line. A line that writes plain letters as \u escapes could hide its name or its time
    # from this first look, so the first look is taken at a copy with those escapes turned back into letters. A very
    # long line is decoded at once instead of being kept, so memory stays small.
    my $scan = sub {
      my ($h, $times) = @_; my @c; my $at = 0; my $last = "";
      while (my $l = <$h>) {
        my $odd = $l =~ /\\u00[2-7]/i;
        my $s = $l; $s =~ s/\\u00([2-7][0-9a-f])/chr(hex($1))/gie if $odd;
        my $use = index($s, "token_count") >= 0;
        next unless $use || $times;
        my $top = ""; while ($s =~ /"timestamp"\s*:\s*"([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+)/g) { $top = $1 if $1 gt $top; }
        $last = $top if $top gt $last;
        next unless $use;
        $top = $top eq "" ? "9" : substr($top, 0, 19);
        if (length($l) > 65536) { $take->($l) unless $bt ne "" && $top lt substr($bt, 0, 19); next; }
        push @c, [$top, $at++, $l];
      }
      for my $e (sort { $b->[0] cmp $a->[0] || $a->[1] <=> $b->[1] } @c) {
        last if $bt ne "" && $e->[0] lt substr($bt, 0, 19);
        $take->($e->[2]);
      }
      return $last;
    };
    require Time::Local;
    my $secs = sub { $_[0] =~ /^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})/ or return;
      return eval { Time::Local::timegm($6, $5, $4, $3, $2 - 1, $1) }; };
    # First only the end of every file, because that is where Codex adds. Then whole, every file that was still in use
    # around the time of the best record: a long tool output can push its newest record far from the end. A file was in
    # use until the last time written in its end, or until it last changed if that is later. The changed time alone is
    # not enough: Windows updates it late while Codex keeps the file open, 19 hours late on one computer.
    my $end = 262144; my @more;
    for (sort { ($b->[1] // 9e15) <=> ($a->[1] // 9e15) || $b->[0] cmp $a->[0] } map { chomp; [$_, (stat $_)[9, 7]] } <STDIN>) {
      my ($f, $mtime, $size) = @$_;
      # An older file that Codex compressed is no longer open, and has no end to jump to.
      if ($f =~ /\.zst$/) { push @more, [$f, $mtime, defined $mtime ? $mtime + 86400 : 9e15]; next; }
      open(my $h, "<", $f) or do { push @unread, $mtime; next; };
      binmode $h;
      my $part = defined $size && $size > $end && seek($h, $size - $end, 0);
      <$h> if $part;  # the rest of a line that began before this part
      my $last = $secs->($scan->($h, $part));
      close $h; next unless $part;
      $last = 9e15 unless defined $last; $last = $mtime if defined $mtime && $mtime > $last;
      push @more, [$f, $mtime, $last];
    }
    for (sort { $b->[2] <=> $a->[2] || $b->[0] cmp $a->[0] } @more) {
      my ($f, $mtime, $last) = @$_; my $have = $secs->($bt); my $h; my $zst = $f =~ /\.zst$/;
      last if defined $have && $last + 120 < $have;
      unless ($zst ? open($h, "-|", "zstd", "-dcq", $f) : open($h, "<", $f)) { push @unread, $mtime; next; }
      binmode $h; $scan->($h, 0);
      # A compressed file that could not be unpacked to its end may hold a newer record than the ones seen.
      push @unread, $mtime if !close($h) && $zst;
    }
    # A file that could not be read matters only if it changed after the best record was written.
    my $missed = 0;
    if (@unread) {
      my $limit = 0;
      if ($bt =~ /^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})/) { require Time::Local; $limit = eval { Time::Local::timegm($6, $5, $4, $3, $2 - 1, $1) } // 0; }
      $missed = grep { !defined $_ || $_ + 120 >= $limit } @unread;
    }
    if ($best) { $best .= qq(,"unread":$missed) if $missed; }
    elsif ($missed) { print qq(unread "unread":$missed\n); }
    print "$shown $best\n" if $best;
  } elsif ($cmd eq "stopinfo") {
    # How Codex itself classed a failed turn, from the session files named on standard input: only limit classes, and
    # only records written since the run began.
    my @t = gmtime(shift); my $since = sprintf("%04d-%02d-%02dT%02d:%02d:%02d", $t[5] + 1900, $t[4] + 1, @t[3, 2, 1, 0]);
    while (my $f = <STDIN>) {
      chomp $f; open(my $h, "<", $f) or next; binmode $h;
      while (my $l = <$h>) {
        next unless index($l, "codex_error_info") >= 0;
        my $d = eval { $js->decode($l) }; next unless ref $d eq "HASH" && !ref $d->{type} && ($d->{type} // "") eq "event_msg";
        my $t = $d->{timestamp}; next unless defined $t && !ref $t && $t ge $since;
        my $e = ref $d->{payload} eq "HASH" ? $d->{payload}{error} : undef; next unless ref $e eq "HASH";
        my $i = $e->{codex_error_info}; next unless defined $i && !ref $i;
        print "$i\n" if $i =~ /^(usage_limit_exceeded|(api_key|project|organization|gateway)_spend_limit_exceeded)$/;
      }
    }
  } elsif ($cmd eq "tokens") {
    # The tokens a run used, from its session files named on standard input: Codex writes a running total for the
    # session with every usage record, so a run is the total at its end less the total before it began (a fix run
    # resumes the session of its build). Input and output tokens together, cached input included.
    my @t = gmtime(shift); my $since = sprintf("%04d-%02d-%02dT%02d:%02d:%02d", $t[5] + 1900, $t[4] + 1, @t[3, 2, 1, 0]);
    my ($before, $end) = (0, undef);
    while (my $f = <STDIN>) {
      chomp $f; open(my $h, "<", $f) or next; binmode $h;
      while (my $l = <$h>) {
        next unless index($l, "total_token_usage") >= 0;
        my $d = eval { $js->decode($l) }; next unless ref $d eq "HASH" && !ref $d->{type} && ($d->{type} // "") eq "event_msg";
        my $p = $d->{payload}; next unless ref $p eq "HASH" && !ref $p->{type} && ($p->{type} // "") eq "token_count" && ref $p->{info} eq "HASH";
        my $u = $p->{info}{total_token_usage}; next unless ref $u eq "HASH";
        my $n = $u->{total_tokens}; next unless defined $n && !ref $n && $n =~ /^[0-9]+$/;
        my $t = $d->{timestamp}; next unless defined $t && !ref $t;
        if ($t lt $since) { $before = $n if $n > $before; } else { $end = $n if !defined $end || $n > $end; }
      }
    }
    print $end - $before, "\n" if defined $end && $end >= $before;
  } elsif ($cmd eq "said") {
    # The last three messages Codex wrote in a run, for a run that has to go on without its conversation.
    my @m; open(my $h, "<", $ARGV[0]) or exit 1; binmode $h;
    while (my $l = <$h>) {
      my $d = eval { $js->decode($l) }; next unless ref $d eq "HASH" && ($d->{type} // "") eq "item.completed" && ref $d->{item} eq "HASH" && ($d->{item}{type} // "") eq "agent_message";
      my $x = $d->{item}{text}; push @m, substr($x, 0, 3000) if defined $x && !ref $x;
    }
    close $h or exit 1;
    splice(@m, 0, @m - 3) if @m > 3; print "$_\n\n" for @m;
  } elsif ($cmd eq "events") {
    open(my $h, "<", $ARGV[0]) or exit 3; binmode $h;
    while (my $l = <$h>) {
      my $d = eval { $js->decode($l) }; next unless ref $d eq "HASH"; my $t = $d->{type}; next unless defined $t && !ref $t;
      if ($t eq "thread.started") { my $id = $d->{thread_id}; print "thread $id\n" if defined $id && !ref $id && $id =~ /^[A-Za-z0-9_.-]+$/; }
      elsif ($t =~ /^turn\.(started|completed|failed)$/) { print "turn $1\n"; }
      if ($t eq "error" || $t eq "turn.failed") {
        my $m = $t eq "error" ? $d->{message} : (ref $d->{error} eq "HASH" ? $d->{error}{message} : undef);
        if (defined $m && !ref $m) { $m =~ s/\s+/ /g; print "error $m\n"; }
      }
    }
  }' "$@"; }
parser=yes; perl -MJSON::PP -e 1 2>/dev/null || parser=no
# The newest usage record Codex saved, among the files that changed in the last 8 days, so a resumed session counts and
# an old record in a file touched today can't hide a newer one elsewhere. The files are read on this computer;
# only that record's numbers are kept and printed, never the conversation.
reading() {
  [ "$parser" = yes ] || return 0
  # The trailing slash makes find follow a sessions folder that is itself a link. Archived sessions count too.
  for d in "$sessions" "${sessions%/sessions}/archived_sessions"; do
    [ ! -d "$d" ] || find "$d/" \( -name 'rollout-*.jsonl' -o -name 'rollout-*.jsonl.zst' \) -mtime -8 2>/dev/null
  done | js reading "$@"
}
windows() { grep -oE '"(primary|secondary)":\{[^}]*\}' <<< "$1"; }
field() { sed -n "s/.*\"$1\":\([0-9][0-9.]*\).*/\1/p" <<< "$2"; }
ceil() { i=${1%%.*}; case "$1" in *.*[1-9]*) [ "$i" -ge 99 ] || i=$((i + 1)) ;; esac; echo "$i"; }  # 31.5% used counts as 32, but only a full 100 is shown as 100
epoch() { t=${1%%.*}; t=${t%Z}; date -u -d "${t}Z" +%s 2>/dev/null || date -j -u -f '%Y-%m-%dT%H:%M:%S' "$t" +%s 2>/dev/null; }
when() { date -u -d "@$1" '+%Y-%m-%d %H:%M UTC' 2>/dev/null || date -u -r "$1" '+%Y-%m-%d %H:%M UTC'; }
# used <reading> <minutes>: percent used in the window of that length, or n/a when it isn't reported or its reset time has passed.
used() {
  w=$(windows "$1" | grep "\"window_minutes\":$2[,}]" | head -n 1); u=$(field used_percent "$w"); r=$(field resets_at "$w")
  if [ -n "$u" ] && [ -n "$r" ] && [ "$r" -gt "$now" ]; then echo "$(ceil "$u")%"; else echo n/a; fi
}
# run_to: the percentage of a week up to which the user lets Codex run ahead of pace (codex_run_to in plans.md), or
# nothing. A line that is there twice or holds anything but 1 to 84 doesn't count, so the pace rule stays.
run_to() {
  [ -f "$home/plans.md" ] && [ "$(tr -d '\r' < "$home/plans.md" | grep -ciE '^[[:space:]]*codex_run_to[[:space:]]*:')" = 1 ] || return 0
  plan codex_run_to | grep -xE '[1-9]|[1-7][0-9]|8[0-4]'
}
# Check the same fields on the way in and out. A bad replacement leaves the previous note alone.
announcement="$home/reset-announced.txt"; claude_week="$home/claude-week.txt"; action=${1:-}; notes_at=; warned_notes=
week_note() { perl -MTime::Local -e '
  my ($file, $now, $days, @args) = @ARGV;
  my ($date, $value, $saved) = (@args, $now);
  if (!@args) {
    -f $file && open(my $in, "<", $file) or exit 1;
    binmode $in; my $line = <$in>; exit 1 unless defined $line && eof $in;
    ($date, $value, $saved) = $line =~ /\A([^\t]+)\t([^\t]+)\t([1-9][0-9]{0,10})\r?\n\z/;
    exit 1 unless defined $saved && $saved <= $now;
  }
  exit 1 unless $date =~ /\A([0-9]{4})-([0-9]{2})-([0-9]{2}) ([0-9]{2}):([0-9]{2})\z/ && $1 >= 1970;
  my $due = eval { timegm(0, $5, $4, $3, $2-1, $1) };
  exit 1 unless defined $due && $due > $saved && $due <= $saved + $days * 86400;
  if ($days == 7) {
    my $link = $value;
    exit 1 unless utf8::decode($link) && $link =~ m{\Ahttps://[^\s[:cntrl:]]+\z};
  }
  else { exit 1 unless $value =~ /\A(?:0|[1-9][0-9]?|100)\z/; }
  if (@args) {
    my $tmp = "$file.$$";
    open(my $out, ">", $tmp) or exit 2;
    binmode $out;
    print $out "$date\t$value\t$saved\n" and close $out and rename $tmp, $file or do { unlink $tmp; exit 2 };
  }
  print "$due $saved $value\n";
' "$@" 2>/dev/null; }
case "$action" in
  announced|claude-week)
    if [ "$action" = announced ]; then file=$announcement; days=7; args='"YYYY-MM-DD HH:MM" <https link>'
    else file=$claude_week; days=8; args='<percent used, 0-100> "YYYY-MM-DD HH:MM"'; fi
    if [ $# = 2 ] && [ "$2" = none ]; then
      rm -f "$file" || die "cannot remove $file"
      echo "cx: no $action saved"; exit 0
    elif [ $# = 1 ]; then
      [ -e "$file" ] || { echo "cx: no $action saved"; exit 0; }
      note=$(week_note "$file" "$now" "$days") || die "cannot read $file"
    elif [ $# = 3 ]; then
      if [ "$action" = announced ]; then date_arg=$2; value=$3; else date_arg=$3; value=$2; fi
      note=$(week_note "$file" "$now" "$days" "$date_arg" "$value") || {
        [ $? = 1 ] || die "cannot write $file"
        die "expected $args with a real UTC time in the next $days days"
      }
    else die "usage: cx.sh $action [$args|none]"; fi
    read -r due saved value <<< "$note"
    if [ "$action" = announced ]; then echo "cx: reset promised by $(when "$due"), $value (saved $(when "$saved"))"
    else echo "cx: Claude's week: $value% used, resets $(when "$due") (saved $(when "$saved"))"; fi
    exit 0 ;;
esac
# The same run may check both accounts and read them again after Codex finishes.
bad_note() {
  case "$action" in
    limits) notes="$notes  $1$nl" ;;
    read|build|fix) case "$warned_notes" in *"$1"*) ;; *) echo "cx: $1" >&2; warned_notes="$warned_notes$1" ;; esac ;;
  esac
}
week_notes() {
  local note age elapsed
  promised=; short=; notes=
  if [ -e "$announcement" ]; then
    if note=$(week_note "$announcement" "$now" 7); then read -r promised saved_at link <<< "$note"
    else bad_note "Cannot read reset-announced.txt. Ignoring the announcement."; fi
  fi
  if [ -e "$claude_week" ]; then
    if note=$(week_note "$claude_week" "$now" 8); then
      read -r claude_due saved_claude percent <<< "$note"
      age=$((now - saved_claude)); elapsed=$(( (604800 - claude_due + now) * 100 / 604800 ))
      [ "$elapsed" -ge 0 ] || elapsed=0; [ "$elapsed" -le 100 ] || elapsed=100
      notes="$notes  Claude's week: $percent% used, $elapsed% of the time gone, resets $(when "$claude_due"), reading $((age / 3600))h $((age / 60 % 60))m old"
      if [ "$age" -ge 86400 ] || [ "$now" -ge "$claude_due" ]; then notes="$notes, too old to use"
      elif [ "$percent" -ge 85 ] || [ $((percent - elapsed)) -ge 10 ]; then short=$percent; fi
      notes="$notes$nl"
    else bad_note "Cannot read claude-week.txt. Ignoring the Claude reading."; fi
  fi
}
# Keep the record time, including fractions of a second, so a late reader cannot turn the clock back.
remember_week() { perl -e '
  my ($home, $account, $now, $record, $at, $due, $used) = @ARGV;
  my ($plan) = $record =~ /"plan_type":"([A-Za-z0-9_.-]+)"/; $plan //= "unknown";
  $at .= $1 if $record =~ /^[^ ]*?(\.[0-9]+)Z? /;
  exit unless $at >= $due-604800 && $at < time()+1 && $used <= 100;
  my $file = "$home/week-$account.txt";
  exit if -e $file && !-f $file;
  open(my $state, "+>>", $file) or exit;
  flock($state, 2) && seek($state, 0, 0) or exit;
  my $line = <$state> // "";
  if (eof $state && $line =~ /\A([0-9]{10}(?:\.[0-9]+)?) ([0-9]{10}) ([0-9]{1,3}(?:\.[0-9]+)?) ([A-Za-z0-9_.-]+)\r?\n\z/) {
    my ($last, $was, $before, $old) = ($1, $2, $3, $4);
    if ($last >= $was-604800 && $last < $was && $last < time()+1 && $before <= 100) {
      exit if $at <= $last;
      # A run that began before the reset can still write the old week after it. Keep the newer one.
      exit if $due+3600 < $was;
      if ($due > $was+3600 && $due-604800 < $was && $used < $before) {
        my $kind = $plan eq $old ? "early" : "plan-changed";
        my $csv = "$home/resets.csv";
        exit if -e $csv && !-f $csv;
        open(my $log, ">>", $csv) or exit;
        flock($log, 2) or exit;
        print $log "seen,account,used_before,was_due,now_due,plan,kind\n" unless -s $log;
        print $log "$now,$account,$before,$was,$due,$plan,$kind\n" and close $log or exit;
      }
    }
  }
  truncate($state, 0) or exit;
  print $state "$at $due $used $plan\n";
' "$home" "$acct" "$now" "$@" 2>/dev/null; }
early_resets() {
  local count last
  [ -f "$home/resets.csv" ] || return 0
  read -r count last < <(LC_ALL=C awk -F, -v now="$now" '
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "seen,account,used_before,was_due,now_due,plan,kind") exit; next }
    NF == 7 && $1 ~ /^[0-9]+$/ && $2 ~ /^(main|backup)$/ && $3 ~ /^[0-9]+([.][0-9]+)?$/ && $3+0 <= 100 &&
      $4 ~ /^[0-9]+$/ && $5 ~ /^[0-9]+$/ && $6 ~ /^[A-Za-z0-9_.-]+$/ && $7 == "early" &&
      $1 <= now && $1 >= now-30*86400 && $5 > $4+3600 && $5-604800 < $4 && $5-604800 <= $1 && $5 > $1 {
        n++; if ($1 > last) last=$1 }
    END { if (n) print n, last }' "$home/resets.csv" 2>/dev/null) || return 0
  echo "  Early resets seen on this computer in the last 30 days: $count, last $(when "$last"). A chance, not a date: plan on the normal reset."
}
# Use the record time, not the time limits was asked. A young week has a known starting point.
estimate() { perl -MTime::Local -e '
  my ($file, $account, $now, $at, $due, $used, $target) = @ARGV;
  my $start = $due - 604800;
  exit unless $at >= $start && $at <= $now && $at >= $now-86400 && $used < 85;
  my %samples;
  my $young = $start > $now-86400;
  if (!$young && -f $file && open(my $log, "<", $file)) {
    while (<$log>) {
      s/\r?\n\z//; my @f = split /,/;
      next unless @f >= 21 && $f[20] eq $account && $f[11] =~ /\A([0-9]{1,3})%\z/ && $1 <= 100;
      my $points = $1;
      next unless $f[0] =~ /\A([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2})Z\z/ && $1 >= 1970;
      my $time = eval { timegm(0, $5, $4, $3, $2-1, $1) };
      next unless defined $time && $time > $start && $time >= $now-86400 && $time < $at;
      # Runs side by side log late readings. One above the present use belongs to an older week.
      $samples{$time} = $points if $points <= $used && $points >= ($samples{$time} // 0);
    }
  }
  # Within one week use only rises, so the highest line of the first hour is the starting point. Late readings are lower.
  my ($from, $base) = $young ? ($start, 0) : ($at, $used);
  if (!$young && %samples) {
    ($from) = sort { $a <=> $b } keys %samples; $base = 0;
    for (keys %samples) { $base = $samples{$_} if $_ <= $from+3600 && $samples{$_} > $base }
  }
  exit if $at-$from < 10800 || $used-$base < 3;
  my $speed = ($used-$base)*3600/($at-$from);
  my @levels;
  for my $level ($target, 85) {
    next if $used >= $level;
    my $then = $at + ($level-$used)*3600/$speed;
    my @d = gmtime $then;
    my $date = sprintf "%04d-%02d-%02d %02d:%02d UTC", $d[5]+1900, $d[4]+1, @d[3,2,1];
    push @levels, "$level% at $date (" . ($then < $due ? "before" : "at or after") . " the normal reset)";
  }
  printf "  Estimate from past use: %.2f points per hour, %s.\n", $speed, join(", ", @levels);
' "$home/runs-log.csv" "$acct" "$now" "$@" 2>/dev/null; }
# assess <reading>: sets step (0 to 4, or unknown) and report (the lines to show). Each window is judged on its own.
assess() {
  local week= high= reset
  step=0; report=; live=0; stale=0; lifted=; upto=$(run_to); tighter=$(plan tighter | tr 'A-Z' 'a-z')
  if [ "$notes_at" != "$now" ]; then week_notes; notes_at=$now; fi
  week_due=; week_used=; promise_status=
  [ "$parser" = yes ] || { step=unknown; report="  Codex's usage can't be read: perl with its JSON::PP module is not installed$nl"; return 0; }
  [ -n "$1" ] || { step=unknown; report="  No usage record from the last 8 days in $sessions$nl"; return 0; }
  case "$1" in unread*) step=unknown; report="  Codex's session files could not all be read (a compressed file needs the zstd program), and no usage record was found in the rest$nl"; return 0 ;; esac
  while IFS= read -r w; do
    u=$(field used_percent "$w"); m=$(field window_minutes "$w"); r=$(field resets_at "$w")
    if [ "$#" = 2 ]; then
      case "$m" in 300) label="5 hours" ;; 10080) label=week ;; '') label=window ;; *) label="$m minutes" ;; esac
      reset=unknown; [ -z "$r" ] || reset=$(when "$r" 2>/dev/null) || reset=unknown
      [ -z "$u" ] || u=$(ceil "$u")
      report="$report${report:+, }$label ${u:-unknown}${u:+%} resets $reset"
      if [ -z "$u" ] || [ -z "$m" ] || [ "$reset" = unknown ] || [ "$r" -le "$now" ]; then step=unknown
      elif [ "$m" -ge 8640 ]; then week=yes; [ "$u" -lt "$2" ] || high=yes
      elif [ "$u" -ge 85 ]; then high=yes; fi
      continue
    fi
    [ -n "$u" ] || continue
    raw_used=$u; full=${u%%.*}; u=$(ceil "$u"); m=${m%%.*}; m=${m:-0}; r=${r%%.*}
    case "$m" in 300) label="5 hours" ;; 10080) label=week ;; 0) label="a window of unknown length" ;; *) label="$m minutes" ;; esac
    if [ -z "$r" ] || [ "$m" -le 0 ]; then  # no pace without both, but the amount used still counts
      [ -z "$r" ] || [ "$r" -gt "$now" ] || { stale=$((stale + 1)); report="$report  $label: unknown. The last record ($u% used) is older than its reset time. Don't assume the window has reset: ask the user$nl"; continue; }
      live=$((live + 1)); report="$report  $label: $u% used${r:+, resets $(when "$r")}$nl"; s=0; [ "$u" -lt 85 ] || s=3; [ "$full" -lt 100 ] || s=4; [ "$s" -le "$step" ] || step=$s
      continue
    fi
    if [ "$r" -le "$now" ]; then
      stale=$((stale + 1)); report="$report  $label: unknown. The last record ($u% used) is older than its reset time. Don't assume the window has reset: ask the user$nl"
      continue
    fi
    live=$((live + 1)); gone=$(( (m * 60 - (r - now)) * 100 / (m * 60) )); [ "$gone" -ge 0 ] || gone=0
    report="$report  $label: $u% used, $gone% of the time gone, resets $(when "$r")$nl"
    if [ "$m" = 10080 ]; then
      week_due=$r; week_used=$raw_used
      if [ -n "$promised" ]; then
        if [ $((r - m * 60)) -ge "$saved_at" ]; then promise_status="The announced reset has already happened. The record shows a new week."
        elif [ "$now" -ge $((promised + 43200)) ]; then promise_status="The announced reset was not seen. The normal reset counts."
        elif [ "$now" -lt $((promised - 172800)) ]; then promise_status="Reset promised by $(when "$promised"), more than 48 hours away. The normal reset counts."
        else promise_status=active; fi
      fi
    fi
    s=0
    if [ "$m" -ge 1440 ]; then  # pace only means something for a window of a day or more
      [ $((u - gone)) -lt 10 ] || s=1; [ $((u - gone)) -lt 20 ] || s=2
      if [ "$s" -gt 0 ] && [ "$m" = 10080 ] && [ "$promise_status" = active ] && [ "$u" -le 84 ]; then s=0; lifted=announced
      elif [ "$s" -gt 0 ] && [ -n "$upto" ] && [ "$u" -lt "$upto" ]; then s=0; lifted=$upto; fi
    fi
    [ "$u" -lt 85 ] || s=3; [ "$full" -lt 100 ] || s=4  # only a full 100 is the limit, and only that is shown as 100
    [ "$s" -le "$step" ] || step=$s
  done < <(windows "$1")
  if [ "$#" = 2 ]; then
    [ -n "$week" ] || step=unknown
    case "$1" in sign-in*|limit*) step=${1%% *} ;; ok*) ;; *) step=unknown ;; esac
    case "$1" in *'"unread":'*) step=unknown ;; esac
    if [ "$step" = 0 ] && [ -n "$high" ]; then step=used; fi
    return 0
  fi
  # Codex can say outright that a limit or a spend cap is reached, with or without a live window. That always stops.
  if grep -qE '"rate_limit_reached_type":"|"spend_control_reached":true|"ordinary_usage_allowed":false' <<< "$1"; then
    step=4; report="$report  The record says a limit or spend cap is reached$nl"
  elif [ "$live" -eq 0 ]; then step=unknown; [ "$stale" -gt 0 ] || report="  The last record names no usage window$nl"
  elif [ "$step" = 0 ] && [ "$stale" -gt 0 ]; then step=unknown; fi
  # A session file newer than this record could not be read, so a newer record may exist. A stop still stands.
  if grep -qE '"unread":[1-9]' <<< "$1"; then
    report="$report  $(field unread "$1") newer session file(s) could not be read to the end (a compressed file needs the zstd program), so this may not be the newest record$nl"
    case "$step" in 0|1|2) step=unknown ;; esac
  fi
  if grep -qE '"(has_credits|unlimited)":true' <<< "$1"; then
    report="$report  Extra credits are on: Codex can keep running past the plan's allowance and spend them. Tell the user$nl"
  fi
  at=$(epoch "${1%% *}")
  case "$action" in limits|read|build|fix)
    if [ -n "$week_due" ] && [ -n "$at" ]; then remember_week "$1" "$at" "$week_due" "$week_used"; fi ;;
  esac
  if [ -n "$at" ] && [ $((now - at)) -gt 10800 ]; then report="$report  This record is $(( (now - at) / 3600 )) hours old. Codex use since then isn't counted$nl"; fi
}
advice() {
  case "$1" in 1|2|3) if spare; then echo "step $1 on the $acct account, but the $(other "$acct") account has room and takes over: use the roles that were chosen"; return; fi ;; esac
  case "$1" in 1|2) if [ -n "$short" ]; then
    echo "step $1: Claude's week is short too ($short% used). Don't move building or planning to Claude. Codex keeps work needed now. Let other work wait. Leave running work alone."
    return
  fi ;; esac
  case "$1" in
    unknown) echo "step unknown: say that Codex's usage is unknown, and ask before a Big task or a long run" ;;
    0) if [ "$lifted" = announced ]; then echo "step 0: ahead of pace. Steps 1 and 2 are lifted through 84% because the provider promised a reset by $(when "$promised") ($link). The reset has not yet been seen in the usage record. Plan on the normal reset."
       elif [ -n "$lifted" ]; then echo "step 0: ahead of pace, which plans.md allows until $lifted% is used (codex_run_to). Use the roles that were chosen"
       else echo "step 0: on pace. Use the roles that were chosen"; fi ;;
    1) if [ "$tighter" = claude ]; then echo "step 1: Codex is ahead of pace, but Claude is the tighter plan. Ask the user before moving work to Claude"
       elif [ "$(tr 'A-Z' 'a-z' <<< "${CX_LEAD:-$(plan lead)}")" = planner ]; then echo "step 1: ahead of pace. Codex stops planning work that is not in Max quality: Claude plans it. Its reviews and its part in Big decisions stay"
       else echo "step 1: ahead of pace. Codex stops building work that is not in Max quality. Its reviews and its part in Big decisions stay"; fi ;;
    2) if [ "$tighter" = claude ]; then echo "step 2: Codex is far ahead of pace, but Claude is the tighter plan. Ask the user before moving work to Claude"
       else echo "step 2: far ahead of pace. Codex only for work in Max quality: Big decisions, risky changes, creative work, and tasks the user put in Max quality"; fi ;;
    3) echo "step 3: 85% or more used. Tell the user the number and the reset time, and wait for their answer before any Codex run.$([ "$tighter" = claude ] || echo " Work that is not in Max quality goes on without Codex as in step 2.") The script refuses a run without CX_LOW_OK=<the task's run folder name>, which is only for after their OK" ;;
    4) if [ "${2:-}" = "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ] && [ -n "${2:-}" ]; then echo "step 4 in the last record, but the user let Codex run again after it (cx.sh resume). Runs may start. Codex stops again if a run hits the limit or a new record shows it"
       else echo "step 4: the limit is reached, or the record shows 100% used. Codex is stopped until the user decides$(carry)"; fi ;;
  esac
}
# A reached limit is saved, so that no later run starts until the user has decided. A passed reset time never clears it.
unsaved=
is_full() { windows "$1" | grep -E '"used_percent":[1-9][0-9][0-9]'; }
# resets <reading>: three times from a used-up account's record: the reset of its fullest window (the later one when two
# are equally full), the latest reset of all, and the latest one that has passed (0 if none). The last record before a
# limit is often just under 100% (98%, say), so the fullest window is the one that ran out, not only one that reads 100%.
resets() {
  windows "$1" | sed -n 's/.*"used_percent":\([0-9.]*\).*"resets_at":\([0-9][0-9]*\).*/0\1 \2/p' | LC_ALL=C awk -v now="$now" -v past=0 '
    { u = $1 + 0; if (u > 100) u = 100; if (NR == 1 || u > top || (u == top && $2 + 0 > full + 0)) { top = u; full = $2 }
      if ($2 + 0 > last + 0) last = $2; if ($2 + 0 <= now + 0 && $2 + 0 > past + 0) past = $2 } END { if (NR) print full, last, past }'
}
# look <account>: that account's newest usage record, as rec, with its step and report. The account in use stays.
look() { local was=$acct; use "$1"; rec=$(reading); assess "$rec"; use "$was"; }
# Writers use the launch lock so a fresh warning cannot replace the one being checked for removal.
account_mark() {
  perl -e "$gate$time_key"'
    my ($op, $mark, $rec) = @ARGV;
    sub warning_key {
      my ($text) = @_;
      my ($at) = $text =~ /^record: (\S+)/m;
      if (defined $at && ($at eq "none" || $at eq "unread")) {
        ($at) = $text =~ /^Out since (\S+Z):/;
        # Older warnings gave only minutes: a reading from that same minute may be from before the limit.
        $at =~ s/(T\d\d:\d\d)Z$/$1:59.999999Z/ if defined $at;
      }
      return unless defined $at && $at =~ /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z?$/;
      return time_key($at);
    }
    my $saved;
    if (-s $mark) {
      open(my $f, "<", $mark) or exit 1;
      $saved = warning_key(join("", <$f>));
      close $f;
    }
    if ($op eq "save") {
      my $text = join("", <STDIN>);
      my $at = warning_key($text);
      # A delayed writer cannot move the warning back. A retry at the same
      # reading still needs to update which reset was tried.
      exit 0 if defined $saved && defined $at && $at lt $saved;
      open(my $f, ">", $mark) or exit 1;
      print $f $text or exit 1;
      close $f or exit 1;
      exit 0;
    }
    my $at = warning_key("record: $rec");
    exit 1 unless defined $saved && defined $at && $at ge $saved;
    if ($op eq "compare") { print $at gt $saved ? "newer" : "same"; }
    elsif ($op eq "clear" && $at gt $saved) { unlink $mark; }
  ' "$stopfile" "$1" "$home/codex-out-$2.txt" "${3:-}"
}
# room <account>: can runs use it? Sets rec, step and report. No while its record shows the limit, or a run found it to
# be out and no newer record shows room. Yes again once the fullest window's reset time passed 5 minutes ago or more:
# the next run is the test. If that one finds it still out, a reset time up to then doesn't count again ("tried"), and
# the latest reset time in the record is the next to count.
room() {
  look "$1"; local mark="$home/codex-out-$1.txt" full last past r tried
  if [ -s "$mark" ]; then
    # Neither a previous resume nor a reset from an older reading overrides this warning.
    case "$(account_mark compare "$1" "$rec")" in
      newer) case "$step" in 0|1|2|3) return 0 ;; esac ;;
      same) ;;  # the recorded reset may now be due
      *) return 1 ;;
    esac
  elif [ -n "$rec" ] && [ "$rec" = "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ]; then return 0
  elif [ "$step" != 4 ] && ! is_full "$rec" >/dev/null; then return 0; fi
  read -r full last past <<< "$(resets "$rec")"; tried=$(sed -n 's/^tried: //p' "$mark" 2>/dev/null)
  for r in $full $last; do [ "$r" -gt $((now - 300)) ] || [ "$r" -le "${tried:-0}" ] || return 0; done
  return 1
}
# pick: use the account that comes first if it has room, else the other. Fails when neither has room.
pick() {
  local a; for a in "$pref" "$(other "$pref")"; do if room "$a"; then use "$a"; return 0; fi; done
  use "$pref"; look "$pref"; return 1
}
# spare: does the account not in use have plenty left? Then the pace and the 85% question of the one in use don't matter.
spare() { [ "$two" = yes ] || return 1; local s=$step r=$report c=$rec ok=1; if room "$(other "$acct")"; then case "$step" in 0|1|2) ok=0 ;; *) [ -n "$rec" ] || ok=0 ;; esac; fi; step=$s; report=$r; rec=$c; return $ok; }
# The limit of the account in use is reached: note it, and see whether the other one has room. If not, Codex is stopped.
out_of() {
  local why=$1 full last past since; switched=
  if [ "$two" = yes ]; then
    read -r full last past <<< "$(resets "$2")"
    case "$2" in
      ''|unread*) since=$(perl -MTime::HiRes=gettimeofday -MPOSIX=strftime -e '
        my ($s, $us) = gettimeofday(); printf "%s.%06dZ", strftime("%Y-%m-%dT%H:%M:%S", gmtime($s)), $us;') ;;
      *) since=$(date -u +%Y-%m-%dT%H:%MZ) ;;
    esac
    printf 'Out since %s: %s\ntried: %s\nrecord: %s\n' "$since" "$1" "${past:-0}" "${2:-none}" |
      account_mark save "$acct" || echo "cx: could not save $home/codex-out-$acct.txt. The next run may try the $acct account again. Tell the user" >&2
    [ "$2" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ] || rm -f "$home/codex-resumed.txt" 2>/dev/null
    if [ -z "$threshold" ]; then
      if room "$(other "$acct")"; then switched=yes; return 0; fi
      why="$1, and the $(other "$acct") account has no room either"
    fi
  elif [ -n "$backup" ]; then why="$1. The second account was not used: $(backup_why)"; fi
  stop_codex "$why" "$2"
}
# Stop writers and every launch take the same lock. Perl closes it on exec, so independent runs
# can overlap. Keep the lock file in place so waiters always lock the same file.
gate='use strict; my $stop = shift; my $lock;
  open($lock, ">>", "$stop.lock") && flock($lock, 2) or die "cannot lock $stop: $!\n";'
stop_codex() {
  printf 'Codex stopped %s\nWhy: %s\nUsage record: %s\nOnly the user restarts it. After their OK: cx.sh resume\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$1" "${2:-none}" |
    perl -e "$gate"'
      unless (-s $stop) {
        open(my $f, ">", $stop) or exit 1;
        print $f <STDIN>;
        close $f;
      }
      unlink $ARGV[0];
    ' "$stopfile" "$home/codex-resumed.txt" 2>/dev/null
  if [ ! -s "$stopfile" ] || [ -e "$home/codex-resumed.txt" ]; then
    unsaved="cx: CODEX IS STOPPED ($1), but the stop could not be saved in $home. Start no Codex run. Tell the user that the folder can't be written and that nothing will block the next run"
    return 1
  fi
}
# carry-on counts only when plans.md has that one line once: a doubled or empty line means the user must be asked.
carry() { [ -f "$home/plans.md" ] && [ "$(tr -d '\r' < "$home/plans.md" | grep -ciE '^[[:space:]]*codex_out[[:space:]]*:')" = 1 ] && [ "$(plan codex_out | tr 'A-Z' 'a-z')" = carry-on ] || return 0; echo ". plans.md says codex_out: carry-on, so ordinary work carries on with Claude alone, marked as not reviewed by Codex. Big, risky and creative work, and any task in Max quality, waits for the user"; }
stopped() { echo "cx: CODEX IS STOPPED. $(sed -n 2p "$stopfile"). Start no Codex run, not even a retry. Save progress and report to the user, who decides. Never assume a reset. After their OK: cx.sh resume$(carry)"; }
# The user's subscriptions and the modes they chose for them, saved once in plans.md.
plans() {
  # The plans file is about the main account: the second one can have another plan.
  use main; p=$(sed -n 's/.*"plan_type":"\([^"]*\)".*/\1/p' <<< "$(reading)"); use "$pref"; [ -z "$p" ] || echo "cx: Codex reports the ChatGPT plan as: $p"
  if [ ! -s "$home/plans.md" ]; then
    echo "cx: plans: not set. Ask the user which Claude and ChatGPT plans they have and which runs out first, let them choose the modes, then save $home/plans.md"; return 0
  fi
  bad=
  for want in 'claude_plan:' 'claude_model:' 'chatgpt_plan:' 'tighter:codex|claude|neither|unknown' 'budget:codex-first|claude-first|best value|two lanes|max quality' 'lead:auto|supervisor|planner|lead' '?codex_out:ask|carry-on' '?codex_run_to:[1-9]|[1-7][0-9]|8[0-4]' '?clear_jobs:claude|codex' '?codex_backup:' '?codex_first:main|backup'; do
    optional=; case "$want" in '?'*) optional=1; want=${want#?} ;; esac
    key=${want%%:*}; values=${want#*:}; count=$(tr -d '\r' < "$home/plans.md" | grep -ciE "^[[:space:]]*$key[[:space:]]*:"); value=$(plan "$key" | tr 'A-Z' 'a-z')
    if [ -n "$optional" ] && [ "$count" -eq 0 ]; then continue
    elif [ "$count" -ne 1 ] || [ -z "$value" ]; then bad="$bad  '$key:' must be there once, with a value (found $count)$nl"
    elif [ -n "$values" ] && ! grep -qxE "($values)" <<< "$value"; then bad="$bad  '$key:' must be one of: $values$nl"; fi
  done
  saw=$(plan codex_reports)
  if [ -n "$bad" ]; then printf 'cx: plans: incomplete. Ask the user and save the file again:\n%s' "$bad"
  elif [ -n "$saw" ] && [ -n "$p" ] && [ "$saw" != "$p" ]; then echo "cx: plans: changed. Codex reported '$saw' when these were saved and reports '$p' now. Ask the user whether their plans changed, and save the file again"
  else echo "cx: plans: ok"
    [ -n "$saw" ] || [ -z "$p" ] || echo "cx: plans.md has no codex_reports line, so a later change of plan would go unnoticed. Add this line now: codex_reports: $p"
  fi
  if [ -n "$(tr -d '\r' < "$home/plans.md" | grep -iE '^[[:space:]]*codex_backup[[:space:]]*:')" ]; then
    why=$(backup_why)
    if [ -n "$why" ]; then echo "cx: second account: can't be used. $why"
    else pick; echo "cx: second account: $backup. The $pref account comes first, and runs use the $acct account now"; fi
  elif [ -n "$(plan codex_first)" ]; then echo "cx: codex_first needs a codex_backup line that names the second account's folder. Runs use the main account"; fi
  echo "cx: saved in $home/plans.md:"; cat "$home/plans.md"
}
if [ "${1:-}" = plans ]; then plans; exit 0; fi
# Sign-in gets 15 seconds and the server 20: on a Windows PC they took about 3 and 2, and a busy one is slower. A
# timeout can add five seconds for shutdown. A sign-in timeout ends the check before the server.
live_reading() {
  CODEX_HOME="${CODEX_HOME:-$main_home}" perl_limited 1 20 perl -MIPC::Open2 -MJSON::PP -e '
    my $pid = open2(my $from, my $to, @ARGV);
    $SIG{TERM} = "IGNORE";  # keep the group supervised through the grace period
    $SIG{PIPE} = "IGNORE";
    my $reply = sub {
      my $id = shift;
      while (my $line = <$from>) {
        my $d = eval { decode_json($line) };
        next unless ref $d eq "HASH" && ($d->{id} // "") eq $id && !exists $d->{method};
        return $line if $id == 2;
        return exists $d->{result} && !exists $d->{error};
      }
      return;
    };
    print $to qq({"id":1,"method":"initialize","params":{"clientInfo":{"name":"codex-handoff","title":"codex-handoff","version":"cx"}}}\n);
    if ($reply->(1)) {
      print $to qq({"method":"initialized"}\n{"id":2,"method":"account/rateLimits/read"}\n);
      $| = 1; print scalar $reply->(2);
    }
    close $to; close $from; waitpid $pid, 0;
  ' "$codex" app-server 2>/dev/null | js live
}
# Use the normal choice, even when a spare account would waive the ordinary
# 85% check. Keep the session baseline for the run log and post-run comparison.
may_start() {
  local action=may-start source=live data problem=
  [ "$two" = no ] || pick || :
  # The answer is one line, so what zstd says about a damaged file is left out: such a file counts as unknown.
  # Compare like with like, including a permission denial already present before the start.
  [ "$1" != run ] || before=$(reading guarded)
  if [ -e "$stopfile" ]; then source="session files"; data=$(reading strict 2>/dev/null)
  elif ! problem=$( (signed_in 15) 2>&1 ); then data=sign-in
  else
    data=; [ "$parser" = yes ] && data=$(live_reading)
    if [ -z "$data" ]; then source="session files"; data=$(reading strict 2>/dev/null); fi
  fi
  now=$(date +%s)
  assess "${data:-unknown}" "$threshold"
  report=${report%$'\n'}  # ordinary assess diagnostics include their own newline
  [ ! -e "$stopfile" ] || step=stopped
  if [ "$step" != 0 ]; then
    [ "$step" != sign-in ] || [ -z "$problem" ] || report=$(tr '\r\n' '  ' <<< "${problem##*problem: }")
    printf 'no: %s: %s (%s) %s\n' "$step" "$acct" "$source" "${report:-no usable windows}"
    return 1
  fi
  [ "$1" = run ] || printf 'yes: %s (%s) %s\n' "$acct" "$source" "$report"
}
if [ "$action" = may-start ]; then may_start check; exit $?; fi
# The plugin version this script belongs to, so that tasks built with different versions can be compared.
version=$(sed -n 's/.*"version"[^"]*"\([^"]*\)".*/\1/p' "$skill_dir/../../.claude-plugin/plugin.json" 2>/dev/null | head -n 1); version=${version:-n/a}
flat() { tr ',\r\n' '   ' <<< "$1" | sed 's/ *$//'; }
# All three CSVs use the same task key. Escape % first so a literal %2C stays distinct from a comma.
task_key() {
  # Keep parent folders below runs so a/todo and b/todo are different tasks.
  local key=${1##*/} root
  for root in "$home/runs" "$homel/runs"; do
    if under "$1" "$root"; then key=${1:${#root}+1}; break; fi
  done
  key=${key//%/%25}; flat "${key//,/%2C}"
}
# Hold the CSV's own lock while Bash runs the supplied script, including any
# header change or duplicate check. Pass record contents as arguments only.
locked_csv() {
  perl -e "$gate"'
    system "bash", "-s", "--", $stop, @ARGV;
    exit($? == 0 ? 0 : 2);
  ' "$@"
}
# What a review was worth: how many findings it made and how many held up when Claude checked them. One line per review
# run in review-results.csv, with the effort and tokens runs-log.csv has for that run, so that reviews that never find
# anything real can be seen and dropped.
if [ "${1:-}" = findings ]; then
  [ $# -eq 5 ] || die "usage: cx.sh findings <run-folder> <review run's name> <findings made> <findings confirmed>"
  frun=$(cd "$2" 2>/dev/null && here) || die "no such run folder: $2"; fname=$3; task=$(task_key "$frun")
  case "$fname" in ''|[.-]*|*[!A-Za-z0-9._-]*) die "not a run name: $fname" ;; esac
  grep -q '^read ' "$frun/$fname-run.txt" 2>/dev/null || die "'$fname' is not a read run in $frun"
  for v in "$4" "$5"; do case "$v" in ''|*[!0-9]*) die "the two counts must be whole numbers: findings made, then findings confirmed" ;; esac; done
  [ "$5" -le "$4" ] || die "more findings confirmed ($5) than made ($4)"
  res="$home/review-results.csv"
  was=$(tr -d '\r' < "$home/runs-log.csv" 2>/dev/null | TASK_KEY="$task" awk -F, -v r="$fname" '(":" $2) == (":" ENVIRON["TASK_KEY"]) && (":" $3) == (":" r) { e = $5; k = $19 } END { print (e == "" ? "n/a" : e) "," (k == "" ? "n/a" : k) }')
  locked_csv "$res" "$task" "$fname" "$(date -u +%Y-%m-%dT%H:%MZ),$task,$fname,${was:-n/a,n/a},$4,$5" <<'CSV' || exit 2
  res=$1 task=$2 fname=$3
  [ -s "$res" ] || echo "date,task,run,effort,tokens,found,confirmed" > "$res" || { echo "cx: cannot write $res" >&2; exit 2; }
  if TASK_KEY="$task" awk -F, -v r="$fname" '(":" $2) == (":" ENVIRON["TASK_KEY"]) && (":" $3) == (":" r) { hit = 1 } END { exit !hit }' "$res"; then
    echo "cx: the findings of '$fname' are already recorded in $res" >&2; exit 2
  fi
  echo "$4" >> "$res" || { echo "cx: cannot write $res" >&2; exit 2; }
CSV
  echo "cx: recorded in $res: $fname made $4 findings, $5 confirmed"; exit 0
fi
# One line per finished task in pieces.csv, whoever built it: runs-log.csv knows only what Codex did. Claude's tokens are
# added up from this session's own record on this computer (its subagents' too), from the start of the task to now. Only
# the token counts are read. n/a means they couldn't be read, or another session started the task.
if [ "${1:-}" = piece ]; then
  how="usage: cx.sh piece start <run-folder>, or cx.sh piece done <run-folder> <builder> <reviewer> <findings made|n/a> <confirmed|n/a> <repairs> <handed over: yes|no> [batch]"
  prun=$(cd "${3:-/none}" 2>/dev/null && here) || die "no such run folder: ${3:-}. $how"
  under "$prun" "$home/runs" || under "$prun" "$homel/runs" || die "run folder must be under $home/runs: $prun"
  mark="$prun/piece.txt"; me=${CLAUDE_CODE_SESSION_ID:-}; case "$me" in *[!A-Za-z0-9-]*) me= ;; esac
  if [ "${2:-}" = start ]; then
    [ $# -eq 3 ] || die "$how"
    [ ! -e "$mark" ] || die "this task was already started: $mark"
    printf 'start: %s\nsession: %s\n' "$now" "${me:-none}" > "$mark" || die "cannot write $mark"
    echo "cx: started: $(basename "$prun")"; exit 0
  fi
  [ "${2:-}" = done ] && [ $# -ge 9 ] && [ $# -le 10 ] || die "$how"
  case "$4" in claude|codex|both) ;; *) die "the builder must be claude, codex or both" ;; esac
  case "$5" in claude|codex|both|none) ;; *) die "the reviewer must be claude, codex, both or none" ;; esac
  case "$6,$7" in n/a,n/a) ;; ,*|*,|*[!0-9,]*) die "the findings must be two whole numbers, made then confirmed, or n/a twice" ;; *) [ "$7" -le "$6" ] || die "more findings confirmed ($7) than made ($6)" ;; esac
  case "$8" in ''|*[!0-9]*) die "the repairs must be a whole number" ;; esac
  case "$9" in yes|no) ;; *) die "handed over must be yes or no" ;; esac
  batch=${10:-n/a}; case "$batch" in *[!A-Za-z0-9._/-]*) die "a batch name may only use letters, digits, dot, dash and underscore" ;; esac
  begun=$(sed -n 's/^start: \([0-9][0-9]*\)$/\1/p' "$mark" 2>/dev/null); [ -n "$begun" ] || die "this task has no start: run cx.sh piece start $3 when a task begins"
  ! grep -q '^end: ' "$mark" || die "this task is already in pieces.csv"
  task=$(task_key "$prun"); iso() { date -u -d "@$1" +%Y-%m-%dT%H:%MZ 2>/dev/null || date -u -r "$1" +%Y-%m-%dT%H:%MZ; }
  cx=$(cat "$home/runs-log.csv" 2>/dev/null | tr -d '\r' | TASK_KEY="$task" awk -F, -v from="$(iso "$begun")" '
    (":" $2) == (":" ENVIRON["TASK_KEY"]) && $1 >= from { n++; if ($4 == "fix") f++; m += $7; if ($19 ~ /^[0-9]+$/) k += $19; else gap = 1 } END { print n + 0 "," f + 0 "," m + 0 "," (gap ? "n/a" : k + 0) }')
  # Claude's tokens: this session's own record and its subagents', messages from the start of the task to now, each once.
  claude=n/a,n/a,n/a shared=n/a
  if [ -n "$me" ] && grep -qx "session: $me" "$mark"; then
    claude=$(perl -MJSON::PP -MTime::Local -e '
      my ($dir, $id, $from) = @ARGV; my $js = JSON::PP->new->utf8; my %u;
      my @top = glob(quotemeta($dir) . "/projects/*/$id.jsonl"); @top or do { print "n/a,n/a,n/a"; exit };
      my @all = (@top, glob(quotemeta($dir) . "/projects/*/$id/subagents/*.jsonl"), glob(quotemeta($dir) . "/projects/*/$id/subagents/*/*.jsonl"));
      for my $f (@all) {
        next if (stat $f)[9] < $from; open(my $h, "<", $f) or do { print "n/a,n/a,n/a"; exit };
        while (my $l = <$h>) {
          next unless index($l, "\"output_tokens\"") >= 0 && index($l, "\"assistant\"") >= 0;
          my $d = eval { $js->decode($l) }; next unless ref $d eq "HASH" && ($d->{type} // "") eq "assistant" && ref $d->{message} eq "HASH" && ref $d->{message}{usage} eq "HASH";
          next unless ($d->{timestamp} // "") =~ /^(\d+)-(\d+)-(\d+)T(\d+):(\d+):(\d+)/ && timegm($6, $5, $4, $3, $2 - 1, $1) >= $from;
          my $x = $d->{message}{usage}; $u{$d->{message}{id} // $d->{uuid} // $.} = [($x->{input_tokens} || 0) + ($x->{cache_creation_input_tokens} || 0), $x->{cache_read_input_tokens} || 0, $x->{output_tokens} || 0];
        }
      }
      my @s = (0, 0, 0); for my $x (values %u) { $s[$_] += $x->[$_] for 0 .. 2 } print %u ? join(",", @s) : "n/a,n/a,n/a";
    ' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" "$me" "$begun" 2>/dev/null) || claude=
    case "$claude" in *,*,*) ;; *) claude=n/a,n/a,n/a ;; esac
    # Another task of the same session that ran in part of that time has its tokens in here too.
    shared=no
    while IFS= read -r other; do
      [ "$other" != "$mark" ] || continue; e=$(sed -n 's/^end: //p' "$other")
      [ -n "$e" ] && [ "$e" -le "$begun" ] || shared=yes
    done < <(find "$home/runs" -maxdepth 2 -name piece.txt -exec grep -lx "session: $me" {} +)
  fi
  pcs="$home/pieces.csv"
  low() { tr ',\r\n' '   ' <<< "$1" | sed 's/ *$//'; }
  start=$(iso "$begun")
  row="$(iso "$now"),$task,$batch,$start,$(( (now - begun + 30) / 60 )),$(low "${CX_BUDGET:-$(plan budget)}"),$(low "${CX_LEAD:-$(plan lead)}"),$4,$5,$6,$7,$8,$9,$cx,$(low "${CX_CLAUDE:-n/a}"),$claude,$shared,$version"
  locked_csv "$pcs" "$task" "$start" "$row" "$mark" "$now" <<'CSV' || exit 2
  pcs=$1 mark=$5
  if grep -q '^end: ' "$mark"; then echo "cx: this task is already in pieces.csv" >&2; exit 2; fi
  [ -s "$pcs" ] || echo "date,task,batch,start,minutes,budget,lead,builder,reviewer,found,confirmed,repairs,handed_over,codex_runs,codex_fixes,codex_minutes,codex_tokens,claude,claude_new_in,claude_cached_in,claude_out,claude_shared,version" > "$pcs" || { echo "cx: cannot write $pcs" >&2; exit 2; }
  # An interruption after append leaves the original row but no end marker.
  # awk -v interprets backslash escapes in Unix folder names.
  saved=$(TASK_KEY="$2" awk -F, -v s="$3" '(":" $2) == (":" ENVIRON["TASK_KEY"]) && $4 == s { print; exit }' "$pcs") || exit 2
  if [ -z "$saved" ]; then
    saved=$4
    printf '%s\n' "$saved" >> "$pcs" || { echo "cx: cannot write $pcs" >&2; exit 2; }
  fi
  echo "end: $6" >> "$mark" || { echo "cx: cannot write $mark" >&2; exit 2; }
  echo "cx: recorded in $pcs: $saved"
CSV
  exit 0
fi
if [ "${1:-}" = resume ]; then
  [ -e "$stopfile" ] || { echo "cx: Codex was not stopped"; exit 0; }
  [ "$parser" = yes ] || die "perl with its JSON::PP module is needed to read Codex's files, and is not installed"
  rd=$(reading); [ "$two" = no ] || rm -f "$home/codex-out-$acct.txt" 2>/dev/null
  { printf '%s\n' "$rd" > "$home/codex-resumed.txt" && [ "$(cat "$home/codex-resumed.txt")" = "$rd" ] && mv "$stopfile" "$home/codex-stopped-$(date -u +%Y%m%dT%H%M%S).md"; } 2>/dev/null
  [ ! -e "$stopfile" ] || { echo "cx: could not resume: $home can't be written. Codex is still stopped" >&2; exit 3; }
  echo "cx: Codex may run again$([ "$two" = no ] || echo ", on the $acct account"). This is only right if the user said so after the stop"; exit 0
fi
if [ "${1:-}" = account ]; then
  if [ "$two" = no ]; then
    [ -z "${2:-}" ] || [ "$2" = main ] || die "there is no second account to use: $(backup_why)"
    echo "cx: account: main, the only one that can be used: $(backup_why)"; exit 0
  fi
  case "${2:-}" in
    '') pick || echo "cx: neither account has room"
        echo "cx: account: $acct. The $pref account comes first$([ ! -s "$home/codex-account.txt" ] || echo ", by the user's choice (cx.sh account auto ends it)"). The backup account's folder is $backup"
        for a in main backup; do [ ! -s "$home/codex-out-$a.txt" ] || echo "  $a: $(head -n 1 "$home/codex-out-$a.txt")"; done ;;
    main|backup)
        # The user says that this account works, so what was known about its limit no longer counts.
        rm -f "$home/codex-out-$2.txt" 2>/dev/null; look "$2"; [ "$step" != 4 ] || printf '%s\n' "$rec" 2>/dev/null > "$home/codex-resumed.txt"
        echo "$2" 2>/dev/null > "$home/codex-account.txt"; [ "$(cat "$home/codex-account.txt" 2>/dev/null)" = "$2" ] || die "cannot write $home/codex-account.txt"
        echo "cx: the $2 account comes first now, until cx.sh account auto. This is only right if the user said so" ;;
    auto) rm -f "$home/codex-account.txt" 2>/dev/null; [ ! -e "$home/codex-account.txt" ] || die "cannot remove $home/codex-account.txt"
          echo "cx: plans.md decides again which account comes first" ;;
    *) die "usage: cx.sh account [main|backup|auto]" ;;
  esac
  exit 0
fi
if [ "${1:-}" = limits ]; then
  none=no
  if [ "$two" = yes ]; then
    pick || none=yes
    [ "$none" = yes ] || echo "cx: runs use the $acct account"
    rd=$rec; s1=$step; r1=$report; lift1=$lifted
  else rd=$(reading); assess "$rd"; fi
  now=$(date +%s)  # a record saved while the files were read is not from the future
  [ -z "$rd" ] || echo "cx: Codex usage, last recorded ${rd%% *} (UTC)"
  printf '%s' "$report"
  printf '%s' "$notes"
  if [ -n "$promised" ]; then
    case "$promise_status" in
      active) [ "$lifted:$step" = announced:0 ] || echo "  The provider promised a reset by $(when "$promised") ($link). Not yet seen in the usage record." ;;
      '') if [ "$now" -ge $((promised + 43200)) ]; then echo "  The announced reset was not seen. The normal reset counts."
          else echo "  Reset promised by $(when "$promised"). No live week to check it against."; fi ;;
      *) echo "  $promise_status" ;;
    esac
  fi
  if [ -n "$week_due" ] && [ -n "$at" ]; then estimate "$at" "$week_due" "$week_used" "${upto:-70}"; fi
  if [ "$two" = yes ]; then
    o=$(other "$acct"); look "$o"; echo "cx: the $o account, not in use${rec:+, last recorded ${rec%% *} (UTC)}"; printf '%s' "$report"
    rec=$rd; step=$s1; report=$r1; lifted=$lift1
    if [ "$none" = yes ] && [ ! -e "$stopfile" ]; then stop_codex "neither account has room" "$rd" || { echo "$unsaved" >&2; exit 3; }; fi
  elif [ "$step" = 4 ] && [ "$rd" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ]; then out_of "the usage record shows the limit" "$rd" || { echo "$unsaved" >&2; exit 3; }; fi
  early_resets
  if [ -e "$stopfile" ]; then stopped; else echo "cx: $(advice "$step" "$rd")"; fi
  exit 0
fi
# panel: the facts behind limits, account and restart-check for a program to read. Unlike limits, it never stops Codex
# and saves nothing about the accounts.
if [ "${1:-}" = panel ]; then
  out() { local IFS=$'\t'; printf '%s\n' "$*"; }
  show() {
    can_run=yes; room "$1" || can_run=no
    rd=$rec; s=$step; at=
    case "$rd" in ''|unread*) ;; *) at=$(epoch "${rd%% *}") ;; esac
    [ "$s" != 4 ] || [ "$rd" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ] || s=resumed
    credits=no; ! grep -qE '"(has_credits|unlimited)":true' <<< "$rd" || credits=yes
    out usage "$1" "$s" "$at" "$credits" "$can_run"
    while IFS= read -r w; do
      u=$(field used_percent "$w"); m=$(field window_minutes "$w"); r=$(field resets_at "$w"); m=${m%%.*}; r=${r%%.*}
      [ -n "$u" ] || continue
      gone=; state=live
      if [ -n "$r" ] && [ "$r" -le "$now" ]; then state=old
      elif [ -n "$r" ] && [ "${m:-0}" -gt 0 ]; then gone=$(( (m * 60 - (r - now)) * 100 / (m * 60) )); [ "$gone" -ge 0 ] || gone=0; fi
      out window "$1" "${m:-0}" "$(ceil "$u")" "$gone" "$r" "$state"
    done < <(windows "$rd")
  }
  can=none; other_room=no; by=auto; [ -z "$backup" ] || { can=$(backup_why); [ -n "$can" ] || can=ok; }
  if [ "$two" = yes ]; then
    pick || :; ! spare || other_room=yes
    case "$(tr -d '\r\n' 2>/dev/null < "$home/codex-account.txt")" in main|backup) by=chosen ;; esac
  fi
  # The account in use, whether the second one can be used, which comes first, who decided that, and whether the other one has plenty left.
  out tz "$(date +%z)"; out account "$acct" "$can" "$pref" "$by" "$other_room"
  show main; [ "$can" != ok ] || show backup
  out end; exit 0
fi
# restart-check reads run folders and looks for visible codex exec processes.
# Shared setup creates the runs and worktrees directories if missing. The check neither starts nor stops Codex runs.
# It can miss work in the Codex app or other terminals, especially when processes can't be listed.
# A run is open while it has a -run.txt and no -exit.txt. A matching process counts as evidence of work in progress.
# Processes that look like a Codex run ("codex exec ..."), as "<pid> <command line>". Fails if they can't be listed.
codex_procs() {
  if (pwd -W) >/dev/null 2>&1; then
    ps1=$(command -v powershell.exe 2>/dev/null) || ps1="${SYSTEMROOT:-C:/Windows}/System32/WindowsPowerShell/v1.0/powershell.exe"
    "$ps1" -NoProfile -NonInteractive -Command '$ErrorActionPreference = "Stop"; Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match "c[o]dex(\.exe|\.cmd|\.js)?.? +exec " } | ForEach-Object { "$($_.ProcessId) $($_.CommandLine)" }' 2>/dev/null | tr -d '\r'
    return "${PIPESTATUS[0]}"
  fi
  all=$(ps -e -ww -o pid=,args= 2>/dev/null) && [ -n "$all" ] || return 1
  awk '/[c]odex(\.exe|\.cmd|\.js)?.? +exec /' <<< "$all" | sed 's/^ *//'
}
mins() { echo $(( ($1 + 30) / 60 )); }
if [ "${1:-}" = restart-check ]; then
  hours=${2:-12}; case "$hours" in ''|*[!0-9]*) die "usage: cx.sh restart-check [hours]   (hours: how far back to list the tasks to pick up again, 12 if left out)" ;; esac
  listed=yes; procs=$(codex_procs) || listed=no
  procs=$(tr '\\' '/' <<< "$procs" | norm); claimed=
  running=; cut=; older=0; recent=
  # One pass over the run folders in perl: a process per file is slow on Windows, where there can be hundreds of runs.
  # Prints the open runs, and the finished ones that ended inside the hours asked for, as
  # state|task|name|mode|work folder|start|end|exit code|time of the last output.
  scan=$(perl -e 'my ($runs, $since) = @ARGV; opendir(my $d, $runs) or exit 0;
    for my $task (sort readdir $d) { next if $task =~ /^\./; opendir(my $t, "$runs/$task") or next;
      for my $f (sort readdir $t) { next unless $f =~ /^(.+)-run\.txt$/; my ($n, $p) = ($1, "$runs/$task/$1");
        my $start = (stat "$p-run.txt")[9] or next; my $end = (stat "$p-exit.txt")[9]; my $out = (stat "$p.jsonl")[9];
        next if defined $end and $end <= $since;
        open(my $h, "<", "$p-run.txt") or next; my $l = <$h> // ""; close $h; $l =~ s/[\r\n|]//g; my ($m, $w) = split / /, $l, 2;
        my $x = ""; if (defined $end and open(my $e, "<", "$p-exit.txt")) { $x = <$e> // ""; $x =~ s/[^0-9]//g }
        print join("|", defined $end ? "done" : "open", $task, $n, $m // "", $w // "", $start, $end // "", $x, $out // ""), "\n" } }' "$home/runs" "$((now - hours * 3600))") || die "could not read $home/runs"
  while IFS='|' read -r state task name m w started ended code out; do
    [ -n "$state" ] || continue
    dir="$home/runs/$task"; age=$((now - started))
    if [ "$state" = done ]; then recent="$recent$ended|$task|$name|finished with exit $code|$w|$dir$nl"; continue; fi
    case "$m" in build) limit=5400 ;; fix) limit=3600 ;; *) limit=1800 ;; esac
    quiet=; [ -z "$out" ] || quiet=", last output $(( (now - out + 30) / 60 )) min ago"
    line="  $task / $name ($m) in $w: started $(( (age + 30) / 60 )) min ago$quiet"
    key=$(norm <<< "/$task/$name.md"); mine=$(grep -F -- "$key" <<< "$procs")
    [ -z "$mine" ] || claimed="$claimed$mine$nl"
    # Without a process list, a run inside its time limit counts as in progress. With one, a run with no process is
    # in progress only in its first minute, before Codex shows up in the list.
    if [ -n "$mine" ] || [ "$age" -lt 60 ] || { [ "$listed" = no ] && [ "$age" -le $((limit + 60)) ]; }; then
      left=$((limit - age)); [ "$left" -gt 0 ] || left=0
      running="$running$line. The script ends it at $((limit / 60)) min, so at most $(mins $left) min more$nl"
    elif [ "$age" -gt $((7 * 86400)) ]; then older=$((older + 1))
    else cut="$cut$line$nl"; [ "$age" -ge $((hours * 3600)) ] || recent="$recent$started|$task|$name|was cut off|$w|$dir$nl"; fi
  done <<< "$scan"
  others=$(grep -vxF -- "$claimed" <<< "$procs" | grep .)
  if [ -n "$running" ] || [ -n "$others" ]; then echo "cx: restart: WAIT. A restart now would cut off Codex."
  elif [ "$listed" = no ]; then echo "cx: restart: Limited check. Processes could not be listed. No active Codex run found. This is no guarantee. Check the Codex app and other terminals for work in progress before restarting."
  else echo "cx: restart: No active Codex run found. This is no guarantee. Check the Codex app and other terminals for work in progress before restarting."; fi
  [ -z "$running" ] || printf 'In progress:\n%s' "$running"
  [ -z "$others" ] || printf 'Codex processes that belong to no open run in %s (started another way, or by an older copy of the script). Check them before restarting:\n%s\n' "$home/runs" "$(sed 's/^/  pid /' <<< "$others" | cut -c1-300)"
  [ -z "$cut" ] || printf 'Cut off earlier (started, never finished, and no process is working on them now). A restart changes nothing for these:\n%s' "$cut"
  [ "$older" -eq 0 ] || echo "Also $older open run(s) older than 7 days, not listed."
  if [ -n "$recent" ]; then
    echo "After the restart, the tasks with a Codex run in the last $hours hours, newest first. Reopen the Claude session of each and tell it:"
    seen="$nl"
    while IFS='|' read -r at task name what w dir; do
      [ -n "$task" ] || continue; case "$seen" in *"$nl$task$nl"*) continue ;; esac; seen="$seen$task$nl"
      case "$what" in
        "was cut off") tell="The computer was restarted. Codex run '$name' of task $task was cut off and has no result. Look at what it left in $w (git status), then decide whether to start it again; it needs a new run name." ;;
        *) tell="The computer was restarted. No Codex run of task $task was cut off: the last one, '$name', $what at $(when "$at"). Its files are in $dir. Carry on from there." ;;
      esac
      printf '  %s (%s)\n    "%s"\n' "$task" "$w" "$tell"
    done < <(sort -t'|' -k1,1nr <<< "$recent")
    [ -z "$running" ] || echo "This list does not count the runs in progress. Run this check again once they have ended."
  else echo "No task had a Codex run in the last $hours hours, so no session needs a message about Codex."; fi
  [ ! -e "$stopfile" ] || echo "Codex is stopped (a reached limit), and stays stopped after a restart."
  echo "This covers Codex runs made with this script in $home and Codex processes on this computer. It does not see what a Claude session is doing in the middle of its own work, or other programs (tests, servers, downloads)."
  exit 0
fi
env_files() { grep -iE '(^|/)(\.env|\.dev\.vars)(\.[^/]*)?$' | grep -qivE '\.(example|sample|template)$'; }
if [ "${1:-}" = check ]; then
  limited 60 "$codex" --version || die "Codex is installed but does not start"
  [ "$parser" = yes ] || die "perl with its JSON::PP module is needed to read Codex's files, and is not installed"
  signed_in
  if [ -n "$backup" ]; then
    [ "$two" = yes ] || die "the second account can't be used: $(backup_why)"
    use "$(other "$pref")"; two_in=$(signed_in 2>&1) || die "the $acct account: ${two_in#cx: }"
    use "$pref"; echo "cx: both accounts are signed in with ChatGPT. The $pref account comes first; the backup account's folder is $backup"
  fi
  echo "cx: ready. Codex is $codex, signed in with ChatGPT. Files go in $home, worktrees in $wthome"; exit 0
fi
[ "$parser" = yes ] || die "perl with its JSON::PP module is needed to read Codex's files, and is not installed"
[ $# -ge 4 ] || die "usage: cx.sh check, cx.sh plans, cx.sh limits, cx.sh resume, cx.sh account, cx.sh restart-check, cx.sh findings, or cx.sh build|read|fix <run-folder> <name> <work-folder> [session-id]"
mode=$1 run=$2 name=$3 work=$4 session=${5:-}
# The run log is only worth analysing if every line says which Claude model worked with Codex.
[ -n "${CX_CLAUDE:-}" ] || die "CX_CLAUDE is not set: put CX_CLAUDE=\"<this session's Claude model>\" (for example CX_CLAUDE=\"Opus 5.5\") in front of the run, or CX_CLAUDE=none when no Claude session is part of it"
case "$name" in ''|[.-]*|*[!A-Za-z0-9._-]*) die "run name may only use letters, digits, dot, dash and underscore, and starts with a letter or digit: $name" ;; esac
run=$(cd "$run" 2>/dev/null && here) || die "no such run folder: $2"
brief="$run/$name-brief.md"
[ -s "$brief" ] || die "missing or empty brief: $brief"
may_change=
if [ "$mode" = build ]; then may_change=$(form paths "$brief" 2>&1) || die "$may_change"; fi
points=$(form ids "$brief" 2>&1) || die "$points"
[ "$mode" = read ] || [ -n "$points" ] || die "the brief has no line that names its numbered points, so the report could not be checked: number the requirements, cases or findings and add a line such as 'Answer each: 1-9, C1-C4' to $brief. For work that can't be answered point by point: 'Answer each: none'"
[ "$points" != none ] || points=
under "$run" "$home/runs" || under "$run" "$homel/runs" || die "run folder must be under $home/runs: $run"
for f in .jsonl .md -stderr.txt -exit.txt -run.txt -part1.jsonl -prompt.md -carry.md -changes.diff -changes.txt; do [ ! -e "$run/$name$f" ] || die "'$name' was already used in this run folder: pick a new name"; done
# Codex refuses to write through a link (a Windows junction), so its own files go by the folder's real path.
out=$(real "$run") || die "cannot open $run"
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
if [ -e "$stopfile" ]; then stopped >&2; exit 3; fi
# Rounds in which Codex began or finished a turn for this task. A start that failed before that doesn't count, whatever it logged.
# A log that can't be read counts as a round: the limit must not open because a file is unreadable.
rounds() {
  c=0
  for f in "$run"/$1-run.txt; do
    [ -s "${f%-run.txt}.jsonl" ] && grep -q "^$2 " "$f" || continue
    if e=$(js events "${f%-run.txt}.jsonl" 2>/dev/null); then grep -qE '^turn (started|completed)$' <<< "$e" && c=$((c + 1)); else c=$((c + 1)); fi
  done; echo "$c"
}
allowed=${CX_ROUNDS:-3}; case "$allowed" in 1|2|3) ;; *) die "CX_ROUNDS is the budget mode's number of fix rounds: 1, 2 or 3" ;; esac
over() { [ "${CX_EXTRA_ROUND:-}" = "$name" ] || die "$1 already ran for this task, which is the limit: stop and take what is unresolved to the user. With their OK, put CX_EXTRA_ROUND=$name in front for this one run"; }
case "$mode" in
  build) limit=5400 effort=${CX_EFFORT:-high} ;;
  read)  limit=1800 effort=${CX_EFFORT:-xhigh}
         # A follow-up review checks one fix round against the earlier findings, not the whole change again.
         case "$name" in review-[2-9]|review-[2-9][!0-9]*|review-[1-9][0-9]*) effort=${CX_EFFORT:-high} ;; esac
         case "$name" in review*) [ "$(rounds 'review*' read)" -le "$allowed" ] || over "$((allowed + 1)) reviews" ;; esac ;;
  fix)   limit=3600 effort=${CX_EFFORT:-high}
         mine=no
         # The session must be the one a build in this worktree started, not an id that only appears in its output.
         for f in "$run"/*-run.txt; do
           [ "$(cat "$f" 2>/dev/null)" = "build $work" ] && js events "${f%-run.txt}.jsonl" | grep -qxF "thread $session" && mine=yes
         done
         [ "$mine" = yes ] || die "session $session did not build in this worktree"
         [ "$(rounds '*' fix)" -lt "$allowed" ] || over "$allowed fix rounds" ;;
  *) die "unknown mode: $mode" ;;
esac
case "$effort" in medium|high|xhigh|max) ;; *) die "unknown effort: $effort" ;; esac
# A session lives in the folder of the account that ran it. bring <session> puts the newer copy of it, if the other
# account has one, in the folder of the account in use, so that the same conversation goes on there. The usage records
# in it belong to the other account, so they are left out of the copy. Fails when only an unreadable copy exists.
bring() {
  local to from src dst
  to=$(home_of "$acct"); from=$(home_of "$(other "$acct")")
  src=$(find "$from/sessions/" "$from/archived_sessions/" -name "rollout-*$1*.jsonl" 2>/dev/null | head -n 1)
  dst=$(find "$to/sessions/" "$to/archived_sessions/" -name "rollout-*$1*.jsonl" 2>/dev/null | head -n 1)
  if [ -z "$src" ]; then [ -n "$dst" ] || [ -z "$(find "$from/sessions/" "$from/archived_sessions/" -name "rollout-*$1*" 2>/dev/null | head -n 1)" ]; return; fi
  [ -z "$dst" ] || [ "$src" -nt "$dst" ] || return 0
  dst=${dst:-"$to/${src#"$from"/}"}; mkdir -p "$(dirname "$dst")" 2>/dev/null
  perl -MJSON::PP -e 'my $js = JSON::PP->new->utf8; open(my $h, "<", $ARGV[0]) or exit 1; binmode $h; binmode STDOUT;
    while (my $l = <$h>) {
      if ($l =~ /\\u00[2-7]/i || (index($l, "rate_limits") >= 0 && index($l, "token_count") >= 0)) {
        my $d = eval { $js->decode($l) };
        if (ref $d eq "HASH" && ($d->{type} // "") eq "event_msg" && ref $d->{payload} eq "HASH" &&
            ($d->{payload}{type} // "") eq "token_count" && ref $d->{payload}{rate_limits} eq "HASH") {
          $d->{payload}{rate_limits} = undef; $l = $js->encode($d) . "\n";
        }
      }
      print $l or exit 1;
    }' "$src" 2>/dev/null > "$dst.cx-new" && touch -r "$src" "$dst.cx-new" && mv "$dst.cx-new" "$dst" || { rm -f "$dst.cx-new" 2>/dev/null; return 1; }
}
# Compare only files outside the allowed paths. Include ignored files without putting their contents in Git.
# Keep the names and fingerprints in memory across the run, including any account switch.
outside_files() {
  perl -MFile::Find -MDigest::SHA -MJSON::PP -e '
    use strict;
    my ($phase, $paths) = @ARGV;
    my @allowed = split /\n/, $paths;
    my %now;
    # File::Find normally just warns and skips unreadable directories. Never report a clean comparison then.
    local $SIG{__WARN__} = sub { die @_ };
    find({no_chdir => 1, wanted => sub {
      return if $_ eq ".";
      if (m{/\.git$}) { $File::Find::prune = 1; return }
      my $path = substr($_, 2);
      my $mode = (lstat $_)[2] // die "$_: $!";
      return if -d _;
      for my $p (@allowed) {
        return if $p eq "./" || $path eq $p || ($p =~ m{/$} && index($path, $p) == 0);
      }
      if (-l _) { $now{$path} = "link:" . (readlink($_) // die "$_: $!"); return }
      return unless -f _;
      open(my $h, "<:raw", $_) or die "$_: $!";
      $now{$path} = "$mode:" . Digest::SHA->new(256)->addfile($h)->hexdigest;
    }}, ".");
    if ($phase eq "before") { print encode_json(\%now); exit 0 }
    my $before = decode_json(do { local $/; <STDIN> });
    my @changed = grep { !exists $now{$_} || $now{$_} ne $before->{$_} } keys %$before;
    push @changed, grep { !exists $before->{$_} } keys %now;
    s/[\r\n]/?/g for @changed;
    print @changed ? "cx: CHANGED OUTSIDE THE ALLOWED FILES: " . join(", ", sort @changed) . ".\n"
                   : "cx: only allowed files changed.\n";
  ' -- "$1" "$may_change"
}
# The files in the worktree as they are now, new ones too, as a Git tree. The branch, the index and the files stay as
# they are. Env files are left out.
tree_now() {
  local idx tree; idx=$(mktemp) || return 1
  cp "$(git rev-parse --git-path index)" "$idx" 2>/dev/null || rm -f "$idx"
  GIT_INDEX_FILE=$idx git add -A -- . ':(exclude,glob)**/.env' ':(exclude,glob)**/.env.*' ':(exclude,glob)**/.dev.vars*' 2>/dev/null &&
    tree=$(GIT_INDEX_FILE=$idx git write-tree 2>/dev/null) || tree=
  rm -f "$idx"; [ -n "$tree" ] && echo "$tree"
}
# Work a cut-off run left in the worktree, new files too, is kept as a commit under refs/codex-handoff/. The branch,
# the index and the files stay as they are. Env files are left out.
snapshot() {
  [ "$mode" != read ] || return 0
  local tree c ref; ref="refs/codex-handoff/$(basename "$run")/$name"
  if tree=$(tree_now) &&
    c=$(git -c user.name=codex-handoff -c user.email=codex-handoff@localhost commit-tree "$tree" -p HEAD -m "codex-handoff: $name when it was cut off" 2>/dev/null) &&
    git update-ref "$ref" "$c" 2>/dev/null; then echo "cx: the work so far is in the worktree, and saved as $ref" >&2
  else echo "cx: the work so far is in the worktree. A saved copy of it could not be made" >&2; fi
}
# What a run is told that goes on for a cut-off one: with "same" in the same conversation, else in a new one.
carry_brief() {
  echo "The work was cut off by a usage limit and goes on now. Nothing about the task has changed." || return 1
  [ "$mode" = read ] || echo "What was done so far is in this folder: look at git status and the diff first. In a few lines, say what is done, what is missing and what comes next. Keep finished work, don't redo it." || return 1
  echo "If it is unclear whether a step was completed, check its result before you do it again. Then finish the task and give the complete answer the brief asks for, not only what is new." || return 1
  if [ "$1" = new ]; then
    printf '\nThe conversation of the cut-off run is not available. Its last messages:\n\n' || return 1
    js said "$run/$name-part1.jsonl" || return 1
    [ "$mode" != fix ] || echo "This is a fix of earlier work in this folder. The earlier briefs and answers are in $run (read them, don't change them)." || return 1
    [ -s "$given" ] && printf '\nThe brief:\n\n' && cat "$given" || return 1
  fi
}
write_carry() {
  local file="$run/$name-carry.md"
  carry_brief "$1" > "$file" && [ -s "$file" ] || die "cannot write $file, so the run cannot continue"
}
log="$home/runs-log.csv"; head="date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session,tokens,claude,account,version,answers"
log_run() {  # log_run <name in the log>
  if [ -e "$log" ] && { [ ! -f "$log" ] || [ ! -r "$log" ] || [ ! -w "$log" ]; }; then echo "cx: could not write $log" >&2; return 0; fi
  local row
  row="$(date -u +%Y-%m-%dT%H:%MZ),$(task_key "$run"),$1,$mode,$effort,$(flat "$model"),$(( (now - started + 30) / 60 )),$rc,$done,$result,$week_before,$(used "$after" 10080),$five_before,$(used "$after" 300),$(flat "$(plan tighter)"),$(flat "${CX_BUDGET:-$(plan budget)}"),$(flat "${CX_LEAD:-$(plan lead)}"),$sid,${tokens:-n/a},$(flat "${CX_CLAUDE:-n/a}"),$acct,$version,$answers"
  locked_csv "$log" "$head" "$home" "$row" <<'CSV' || echo "cx: could not write $log" >&2
  log=$1 head=$2 home=$3 tmp="$1.new.$$"
  # A failed reader can leave a valid-looking header in an incomplete replacement.
  set -o pipefail
  # A log from before one of these columns gets it now, with n/a for the runs already there.
  for col in tokens claude account version answers; do
    [ -s "$log" ] || break; was=$(head -n 1 "$log" | tr -d '\r') || exit 2
    case "$head" in "$was,$col"|"$was,$col,"*)
      tr -d '\r' < "$log" | sed "1s/\$/,$col/; 2,\$s/\$/,n\\/a/" > "$tmp" && mv "$tmp" "$log" ||
        { rm -f "$tmp"; exit 2; } ;;
    esac
  done
  # A log that a newer version gave more columns is kept: this run's line gets n/a in them. Only a log with an
  # unrelated header is set aside.
  more=
  if [ -s "$log" ]; then
    was=$(head -n 1 "$log" | tr -d '\r') || exit 2
    case "$was" in
      "$head") ;;
      "$head",*) more=$(sed 's/[^,]//g; s/,/,n\/a/g' <<< "${was#"$head"}") ;;
      *) mv "$log" "$home/runs-log-before-$(date -u +%Y%m%dT%H%M%S).csv" ;;
    esac
  fi
  [ -s "$log" ] || echo "$head" > "$log"
  # A session still open on a version from before a column was added sets the whole log aside on each of its runs
  # (runs-log-before-<time>.csv). Such a file, with this header or an older form of it, is put back in order of date,
  # so that there is one log again. A file with an unrelated header stays where it is.
  if [ "$(head -n 1 "$log" | tr -d '\r')" = "$head" ]; then
    for old in "$home"/runs-log-before-*.csv; do
      [ -s "$old" ] || continue; was=$(head -n 1 "$old" | tr -d '\r')
      case "$head" in "$was"|"$was",*) ;; *) continue ;; esac
      pad=$(sed 's/[^,]//g; s/,/,n\/a/g' <<< "${head#"$was"}")
      { { echo "$head" && { tail -n +2 "$log" && tail -n +2 "$old" | sed "s|\$|$pad|"; } | tr -d '\r' | grep . | LC_ALL=C sort -s -t, -k1,1; } > "$tmp" &&
        mv "$tmp" "$log" && rm -f "$old"; } 2>/dev/null || rm -f "$tmp"
    done
  fi
  echo "$4$more" >> "$log"
CSV
}
model=${CX_MODEL:-gpt-6.3-astra}
answers=n/a
# launch <session to resume, or nothing> <file with what Codex is told> <seconds> [account switch message]
launch() {
  local notice=${4:-}
  # The provider is set here so that one in the user's own settings can't take over.
  set -- "$1" "$2" "$3" exec -m "$model" -c "model_reasoning_effort=$effort" -c model_provider=openai
  if [ "$mode" = read ]; then set -- "$@" --skip-git-repo-check -s read-only; else set -- "$@" -s workspace-write; fi
  [ -z "$1" ] || set -- "$@" resume "$1"
  local input=$2 secs=$3; shift 3
  week_before=$(used "$before" 10080); five_before=$(used "$before" 300); started=$(date +%s); rc=0
  cd -P . 2>/dev/null
  # Check inside the timeout, immediately before exec. Keep timeout errors in the usual file.
  # Until the event log opens, stdout goes to the caller's stderr for the switch message.
  limited "$secs" perl -e "$gate"'
    exit 3 if -e $stop;
    my ($log, $notice) = splice @ARGV, 0, 2;
    print "$notice\n" if length $notice;
    open STDOUT, ">", $log or die "$log: $!";
    exec @ARGV or exit 127;
  ' "$stopfile" "$out/$name.jsonl" "$notice" "$codex" "$@" --json -o "$out/$name.md" - < "$input" >&2 2> "$out/$name-stderr.txt" || rc=$?
  if [ "$rc" = 3 ] && [ ! -e "$out/$name.jsonl" ]; then
    echo 3 > "$run/$name-exit.txt"
    stopped >&2; exit 3
  fi
  ev=$(js events "$run/$name.jsonl")
  done=no; grep -qx 'turn completed' <<< "$ev" && done=yes
  [ -s "$run/$name.md" ] || done=no  # no answer, nothing to show
  sid=$(sed -n 's/^thread //p' <<< "$ev" | head -n 1)
  now=$(date +%s); after=$(reading ${threshold:+guarded}); assess "$after"; switched=
  result=failed; [ "$rc" -eq 0 ] && [ "$done" = yes ] && result=ok
  # Only this run's own error events count, and only Codex's real limit messages: its answer may talk about limits too.
  # A reached limit is known in two ways. First, how Codex itself classed the failed turn in this session's own file,
  # which also covers a spend limit worded by a workspace's administrator. Second, Codex's own limit messages in this
  # run's error events, wherever they stand in the message: Codex can put "Error running remote compact task:" in front.
  # Another error may mention a quota or credits too, so only these exact wordings count.
  class=; [ "$done" = yes ] || [ -z "$sid" ] || class=$(find "$sessions/" "${sessions%/sessions}/archived_sessions/" -name "rollout-*$sid*.jsonl" 2>/dev/null | js stopinfo "$started" | head -n 1)
  tokens=; [ -z "$sid" ] || tokens=$(find "$sessions/" "${sessions%/sessions}/archived_sessions/" -name "rollout-*$sid*.jsonl" 2>/dev/null | js tokens "$started" | head -n 1)
  st=$step; rp=$report
  if [ "$done" = no ] && { [ -n "$class" ] || grep -qE "^error .*(You.{1,3}ve hit your usage limit|Your workspace is out of credits\.|You hit your spend cap |Quota exceeded\. Check your plan and billing details\.|Your API .* has reached its spend limit\.|You.{1,3}ve reached your spend limit\.)" <<< "$ev"; }; then
    result=limit; out_of "the run '$name' hit Codex's limit" "$after"
  elif [ "$st" = 4 ] && [ "$after" != "$before" ]; then out_of "the usage record showed the limit after the run '$name'" "$after"
  elif [ "$result" = ok ] && [ "$two" = yes ] && [ -s "$home/codex-out-$acct.txt" ]; then
    case "$st" in 0|1|2|3) account_mark clear "$acct" "$after" ;; esac
  fi
  ost=$step; orec=$rec; step=$st; report=$rp  # after out_of, ost and orec are about the other account
}
if [ -e "$stopfile" ]; then stopped >&2; exit 3; fi
probe=$(mktemp "$home/.cx-write.XXXXXX" 2>/dev/null) && rm -f "$probe" || die "cannot write in $home, so a reached limit could not be saved: fix that before any Codex run"
if [ -n "$threshold" ]; then
  may_start run || { [ "$step" != stopped ] || exit 3; exit 5; }
elif [ "$two" = yes ]; then
  if ! pick; then stop_codex "neither account had room before the run '$name'" "$rec" && stopped >&2 || echo "$unsaved" >&2; exit 3; fi
  before=$rec
  if [ "$acct" = "$pref" ]; then echo "cx: this run uses the $acct account" >&2; else echo "cx: this run uses the $acct account, because the $pref account is out. Tell the user in the next report" >&2; fi
else
  before=$(reading); assess "$before"
  if [ "$step" = 4 ] && [ "$before" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ]; then
    out_of "the usage record showed the limit before the run '$name'" "$before" && stopped >&2 || echo "$unsaved" >&2; exit 3
  fi
fi
low_ok() { [ "${CX_LOW_OK:-}" = "$(basename "$run")" ]; }
if [ -z "$threshold" ] && [ "$step" = 3 ] && ! low_ok && ! spare; then
  printf '%s' "$report" >&2
  die "85% or more of Codex's allowance is used: tell the user the number and the reset time, and wait for their answer. With their OK for this task, put CX_LOW_OK=$(basename "$run") in front"
fi
[ -n "$threshold" ] || signed_in
[ "$two" = no ] || [ "$mode" != fix ] || bring "$session" || die "session $session was run on the $(other "$acct") account and its file can't be read, so it can't go on here. Give the fix as a build run with a brief that names the review's findings, and count it as a fix round"
# Another copy can have passed the earlier file checks too. Only the creator of the marker may proceed.
if ! (set -C; echo "$mode $work" > "$run/$name-run.txt") 2>/dev/null; then
  [ ! -e "$run/$name-run.txt" ] || die "'$name' was already used in this run folder: pick a new name"
  die "cannot write $run/$name-run.txt, so this round could not be counted"
fi
[ -s "$run/$name-run.txt" ] || die "cannot write $run/$name-run.txt, so this round could not be counted"
given=$brief; before_tree=
if [ -n "$points" ]; then given="$run/$name-prompt.md"; { cat "$brief"; form text "$mode" "$points"; } > "$given" || die "cannot write $given"; fi
[ "$mode" != fix ] || before_tree=$(tree_now)
if [ -n "$may_change" ]; then files_before=$(outside_files before) || files_before=; fi
begun=$(date +%s)
launch "$session" "$given" "$limit"
[ "$result" != limit ] || snapshot
cut=; retry="Nothing is lost: start it again under a new name with a brief that says to go on from the work in the worktree"
if [ "$result" = limit ] && [ -n "$switched" ]; then
  # Go on with the other account in the time this run has left. Prefer the same conversation.
  from=$acct; to=$(other "$acct"); left=$((limit - (now - begun)))
  if [ "$left" -lt 300 ]; then cut="under 5 minutes of this run's time were left"
  elif [ "$ost" = 3 ] && ! low_ok; then cut="85% or more of the $to account is used too, so ask the user first (CX_LOW_OK=$(basename "$run"))"
  else
    use "$to"; why=$(signed_in 2>&1) || { cut="the $to account can't be used. ${why#cx: }"; use "$from"; }
    # A failed copy is not a missing session. Keep the original run and its logs intact.
    if [ -z "$cut" ] && [ -n "$sid" ] && ! bring "$sid"; then
      use "$from"; cut="session $sid could not be copied to the $to account"
      retry="No new conversation started because work may already have been done. Check the worktree and the logs in $run before continuing."
    fi
  fi
  if [ -z "$cut" ]; then
    use "$from"; log_run "$name-part1"; use "$to"
    for f in .jsonl .md -stderr.txt; do [ ! -e "$run/$name$f" ] || mv "$run/$name$f" "$run/$name-part1$f"; done
    old=$sid; same=no; [ -z "$old" ] || [ -z "$(find "$sessions/" "${sessions%/sessions}/archived_sessions/" -name "rollout-*$old*.jsonl" 2>/dev/null | head -n 1)" ] || same=yes
    sleep 1  # the records of the two parts are told apart by their time, in whole seconds
    if [ "$same" = yes ]; then
      before=$orec; write_carry same
      launch "$old" "$run/$name-carry.md" "$left" "cx: THE LIMIT OF THE $(tr 'a-z' 'A-Z' <<< "$from") ACCOUNT IS REACHED. The run goes on with the $to account, in the same conversation"
      left=$((limit - (now - begun)))
      # Codex reports a missing thread on stderr before writing any events.
      if [ "$result" = failed ] && [ "$rc" -ne 0 ] && [ "$rc" -ne 124 ] && [ "$rc" -ne 137 ] && [ "$left" -ge 300 ] &&
         [ -f "$run/$name.jsonl" ] && [ -r "$run/$name.jsonl" ] && [ ! -s "$run/$name.jsonl" ] && [ ! -s "$run/$name.md" ] &&
         perl -e 'my $id = shift; while (<STDIN>) { exit 0 if /\bno rollout found for thread id \Q$id\E(?:\s|$)/ } exit 1' -- "$old" < "$run/$name-stderr.txt"; then
        log_run "$name-part2"; for f in .jsonl .md -stderr.txt; do [ ! -e "$run/$name$f" ] || mv "$run/$name$f" "$run/$name-part2$f"; done
        same=no; sleep 1
      elif [ "$result" = failed ]; then
        echo "cx: could not resume session $old. No new conversation started because work may already have been done. Check the worktree and the logs in $run before continuing." >&2
      fi
    fi
    if [ "$same" = no ]; then
      before=$(reading); write_carry new
      launch "" "$run/$name-carry.md" "$left" "cx: the run goes on with the $to account in a new conversation, with the brief and the work so far"
    fi
    [ "$result" != limit ] || snapshot
    echo "cx: this run began on the $from account and went on with the $to account. Tell the user in the next report" >&2
  fi
fi
echo "$rc" > "$run/$name-exit.txt"
# Did the report answer every point, and did a fix change only what its answers name? A paid run is not refused for
# its report: what is missing is said, and Claude looks there first.
checked=
if [ -n "$may_change" ]; then
  if [ -n "$files_before" ] && comparison=$(outside_files after <<< "$files_before"); then checked="$comparison$nl"
  else checked="cx: could not compare the allowed files. Check the work folder by hand.$nl"; fi
fi
changes=
if [ "$mode" = fix ] && [ "$result" != limit ]; then
  if [ -n "$before_tree" ] && after_tree=$(tree_now) &&
    git diff --no-ext-diff --no-textconv --no-renames "$before_tree" "$after_tree" > "$run/$name-changes.diff" 2>/dev/null; then
    [ ! -s "$run/$name-changes.diff" ] || checked="cx: this round's own diff: $run/$name-changes.diff$nl"
    if (set -o pipefail; git diff --no-ext-diff --no-renames --name-only -z "$before_tree" "$after_tree" 2>/dev/null | tr '\n\0' '?\n' > "$run/$name-changes.txt"); then
      changes="$run/$name-changes.txt"
    else
      rm -f "$run/$name-changes.txt"
      checked="${checked}cx: the list of changed files could not be recorded: compare it by hand$nl"
    fi
  else
    rm -f "$run/$name-changes.diff"
    checked="cx: what this round changed could not be recorded: compare it by hand$nl"
  fi
fi
if [ -n "$points" ] && [ "$result" = ok ]; then
  said=$(form check "$mode" "$points" "$run/$name.md" "$changes")
  answers=$(head -n 1 <<< "$said"); answers=${answers:-n/a}; checked="$checked$(tail -n +2 <<< "$said")$nl"
fi
log_run "$name"
echo "exit=$rc finished=$done effort=$effort session=$sid week=$week_before->$(used "$after" 10080) tokens=${tokens:-n/a}$([ "$two" = no ] || echo " account=$acct")"
printf '%s' "$checked"
# Once Codex is stopped, only the stop is said: the usage step's advice would contradict it.
[ -n "$unsaved" ] || [ -e "$stopfile" ] || [ -n "$switched" ] || echo "cx: $(advice "$step" "$after")"
# An unattended run also needs to have saved the stop, even when the work was finished.
if [ -n "$unsaved" ]; then echo "$unsaved" >&2; [ -z "$threshold" ] && [ "$result" = ok ] || exit 3
elif [ -e "$stopfile" ]; then stopped >&2; [ "$result" = ok ] || exit 3
elif [ -n "$cut" ]; then
  echo "cx: the $acct account's limit is reached, and the run could not go on by itself: $cut. $retry" >&2; exit 4
elif [ -n "$switched" ]; then echo "cx: the $acct account's limit is reached. The next runs use the $(other "$acct") account" >&2; fi
[ "$result" = ok ]
