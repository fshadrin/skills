#!/usr/bin/env bash
# Run Codex once and keep its files together. Windows (Git Bash), macOS and Linux.
# Needs Git, Codex and perl with its JSON::PP module (part of Git for Windows, macOS and most Linux systems).
# Usage: cx.sh check
#        cx.sh plans    (the subscriptions and modes the user saved in plans.md; needs neither Git nor Codex)
#        cx.sh limits   (how much of the ChatGPT plan Codex has used, and how careful to be with it)
#        cx.sh resume   (lets Codex run again after a reached limit; only after the user's OK)
#        cx.sh account [main|backup]   (which ChatGPT account runs use, where plans.md names a backup one; changing it is only for after the user's OK)
#        cx.sh findings <run-folder> <review run's name> <findings made> <findings confirmed>   (what a review was worth, kept in review-results.csv)
#        cx.sh restart-check [hours]   (is a Codex run in progress, so that restarting the computer or Claude would cut it off? Starts nothing)
#        [CX_EFFORT=medium|high|xhigh|max] [CX_MODEL=name] [CX_ROUNDS=1|2|3] [CX_EXTRA_ROUND=<this run's name>] [CX_LOW_OK=<the task's run folder name>] [CX_BUDGET=<mode>] [CX_LEAD=<mode>] cx.sh build|read|fix <run-folder> <name> <work-folder> [session-id, for fix]
# Run folders live in ~/codex-handoff/runs and worktrees in ~/codex-handoff/worktrees.
# CODEX_HANDOFF_HOME moves the whole folder; CODEX_HANDOFF_WORKTREES moves only the worktrees. Both must be full paths.
# Reads <run-folder>/<name>-brief.md. Writes <name>-run.txt (mode and work folder), <name>.md (the answer), <name>.jsonl, <name>-stderr.txt, <name>-exit.txt.
# Adds one line per run to runs-log.csv in the codex-handoff folder, with the tokens the run used where Codex's
# session file gives them.
# Exit 3 means this run did not succeed and Codex is stopped: its usage limit was reached, and codex-stopped.md blocks
# every run until "cx.sh resume" (if that file can't be written, the script says so and nothing blocks the next run). A run that finished its work as the limit was reached exits 0 and prints CODEX IS STOPPED.
# Exit 4 means this run did not succeed because the main account's limit was reached, and later runs use the backup
# account that plans.md names (codex_backup: <full path of a second Codex folder>): start the run again under a new name.
# On the backup account, a run goes back to the main account once the reset time in that account's usage record has passed.
# CX_LOW_OK: at 85% or more used, a run starts only with the user's OK for that task. CX_BUDGET and CX_LEAD name the
# modes this task really runs in, for the log, when they differ from plans.md.
set -u
die() { echo "cx: $*" >&2; exit 2; }
if (pwd -W) >/dev/null 2>&1; then  # Git Bash on Windows: C:/... paths, where upper and lower case are the same
  here() { pwd -W; }; norm() { tr 'A-Z' 'a-z'; }; spelled() { cygpath -m "$1"; }
else here() { pwd -P; }; norm() { cat; }; spelled() { echo "$1"; }; fi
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
case "${1:-}" in plans|limits|resume|restart-check|findings|account) ;; *)
  git --version >/dev/null 2>&1 || die "Git is not installed, or its installation is not finished"
  codex=$(command -v codex.exe || command -v codex.cmd || command -v codex) || die "Codex is not installed" ;;
esac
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
sessions="${CODEX_HOME:-$HOME/.codex}/sessions"; stopfile="$home/codex-stopped.md"; now=$(date +%s); nl=$'\n'
# One value from the user's plans.md.
plan() { [ -f "$home/plans.md" ] && tr -d '\r' < "$home/plans.md" | sed -n "s/^$1: *//p" | sed 's/ *$//'; }
# A backup account: a second ChatGPT account of the user's own, signed in to a Codex folder of its own, which plans.md
# names (codex_backup: <full path>). When the main account's limit is reached, runs go on with that one, and
# codex-on-backup.md says so until the user sends runs back to the main account (cx.sh account main). Codex keeps its
# sign-in, settings and session files in the folder CODEX_HOME names, so a run on the backup account gets that folder.
had_home=${CODEX_HOME+yes}; main_home=${CODEX_HOME:-$HOME/.codex}; backup=$(plan codex_backup | head -n 1); backupfile="$home/codex-on-backup.md"; acct=main; switched=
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
if [ -e "$backupfile" ]; then
  why=$(backup_why)
  if [ -z "$why" ]; then use backup
  else echo "cx: $backupfile says runs use the backup account, but $why. Runs use the main account. Tell the user" >&2; fi
fi
# Codex's files are JSON, so they are read with a JSON parser (perl's JSON::PP), never by matching text: a tool's
# output or a conversation can hold the same words. js reading: the newest usage record, by its own time, among the
# files named on standard input, as "<time> <the fields below>". js events <file>: a run's own events, one per line.
js() { perl -MJSON::PP -e '
  my $cmd = shift; my $js = JSON::PP->new->utf8; binmode STDOUT, ":utf8";
  sub num { my $v = shift; return (defined $v && !ref $v && $v =~ /^-?[0-9]+(\.[0-9]+)?$/) ? $v : "null"; }
  sub str { my $v = shift; return "null" unless defined $v && !ref $v; $v =~ s/[^A-Za-z0-9_.-]//g; return qq("$v"); }
  sub bool { my $v = shift; return "null" unless defined $v; return $v ? "true" : "false"; }
  sub win { my $w = shift; return "null" unless ref $w eq "HASH";
    return sprintf(q({"used_percent":%s,"window_minutes":%s,"resets_at":%s}), num($w->{used_percent}), num($w->{window_minutes}), num($w->{resets_at})); }
  if ($cmd eq "reading") {
    my ($bt, $best, $shown, $worst, @unread) = ("", "", "", -1);
    # One line of a session file: if it is a usage record at least as new as the best so far, it becomes the best.
    my $take = sub {
      my $d = eval { $js->decode($_[0]) }; return unless ref $d eq "HASH" && !ref $d->{type} && ($d->{type} // "") eq "event_msg";
      my $p = $d->{payload}; return unless ref $p eq "HASH" && !ref $p->{type} && ($p->{type} // "") eq "token_count";
      my $r = $p->{rate_limits}; return unless ref $r eq "HASH";
      # The bucket of Codex itself is named codex or has no name. Another bucket counts only for what it says about
      # the whole workspace: a reached limit or spend cap. Its own percentages are not those of Codex.
      my $own = !defined $r->{limit_id} || $r->{limit_id} eq "codex";
      return unless $own || defined $r->{rate_limit_reached_type} || $r->{spend_control_reached};
      my $t = $d->{timestamp}; return unless defined $t && !ref $t && $t =~ /^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z?$/;
      (my $k = $t) =~ s/Z$//; return if $k lt $bt;
      # Two records with the same time: the one that says more is used wins, and a reached limit or spend cap above
      # all, so the answer does not depend on the order of files and lines.
      my $bad = (defined $r->{rate_limit_reached_type} || $r->{spend_control_reached}) ? 1000 : -1;
      if ($own) { for my $w ($r->{primary}, $r->{secondary}) { my $u = ref $w eq "HASH" ? num($w->{used_percent}) : "null"; $bad = $u if $u ne "null" && $u > $bad; } }
      return if $k eq $bt && $bad <= $worst;
      my $c = ref $r->{credits} eq "HASH" ? $r->{credits} : {};
      $bt = $k; $shown = $t; $worst = $bad; $best = sprintf(q("rate_limits":{"primary":%s,"secondary":%s,"credits":{"has_credits":%s,"unlimited":%s},"plan_type":%s,"rate_limit_reached_type":%s,"spend_control_reached":%s}),
        $own ? win($r->{primary}) : "null", $own ? win($r->{secondary}) : "null", bool($c->{has_credits}), bool($c->{unlimited}), str($r->{plan_type}), str($r->{rate_limit_reached_type}), bool($r->{spend_control_reached}));
    };
    while (my $f = <STDIN>) {
      chomp $f; my $h; my $zst = $f =~ /\.zst$/;  # an older file that Codex compressed
      my $mtime = (stat $f)[9];
      unless ($zst ? open($h, "-|", "zstd", "-dcq", $f) : open($h, "<", $f)) { push @unread, $mtime; next; }
      binmode $h;
      # The whole file is read, because a long tool output can push the newest record far from the end. Decoding every
      # record took many seconds with hundreds of long sessions, and only the newest is used. So each line that can be
      # a usage record first gets the latest time written anywhere in it, which its own time cannot exceed, and lines
      # are decoded newest first. A line is skipped only when that time is a whole second older than the best record
      # found so far, in this file or an earlier one, so the result is the same as decoding every line. A line that
      # writes plain letters as \u escapes could hide its name or its time from this first look, so the first look
      # is taken at a copy with those escapes turned back into letters. A very long line is decoded at once instead of being kept, so memory stays small.
      my @c; my $at = 0;
      while (my $l = <$h>) {
        my $odd = $l =~ /\\u00[2-7]/i;
        my $s = $l; $s =~ s/\\u00([2-7][0-9a-f])/chr(hex($1))/gie if $odd;
        next unless index($s, "token_count") >= 0;
        my $top = ""; while ($s =~ /"timestamp"\s*:\s*"([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+)/g) { $top = $1 if $1 gt $top; }
        $top = $top eq "" ? "9" : substr($top, 0, 19);
        if (length($l) > 65536) { $take->($l) unless $bt ne "" && $top lt substr($bt, 0, 19); next; }
        push @c, [$top, $at++, $l];
      }
      # A compressed file that could not be unpacked to its end may hold a newer record than the ones seen.
      push @unread, $mtime if !close($h) && $zst;
      for my $e (sort { $b->[0] cmp $a->[0] || $a->[1] <=> $b->[1] } @c) {
        last if $bt ne "" && $e->[0] lt substr($bt, 0, 19);
        $take->($e->[2]);
      }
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
# an old record in a file touched today can't hide a newer one elsewhere. The files are scanned whole, on this computer;
# only that record's numbers are kept and printed, never the conversation.
reading() {
  [ "$parser" = yes ] || return 0
  # The trailing slash makes find follow a sessions folder that is itself a link. Archived sessions count too.
  for d in "$sessions" "${sessions%/sessions}/archived_sessions"; do
    [ ! -d "$d" ] || find "$d/" \( -name 'rollout-*.jsonl' -o -name 'rollout-*.jsonl.zst' \) -mtime -8 2>/dev/null
  done | sort -r | js reading  # newest names first, so older lines are skipped sooner; the result does not depend on the order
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
# assess <reading>: sets step (0 to 4, or unknown) and report (the lines to show). Each window is judged on its own.
assess() {
  step=0; report=; live=0; stale=0; tighter=$(plan tighter | tr 'A-Z' 'a-z')
  [ "$parser" = yes ] || { step=unknown; report="  Codex's usage can't be read: perl with its JSON::PP module is not installed$nl"; return 0; }
  [ -n "$1" ] || { step=unknown; report="  No usage record from the last 8 days in $sessions$nl"; return 0; }
  case "$1" in unread*) step=unknown; report="  Codex's session files could not all be read (a compressed file needs the zstd program), and no usage record was found in the rest$nl"; return 0 ;; esac
  while IFS= read -r w; do
    u=$(field used_percent "$w"); m=$(field window_minutes "$w"); r=$(field resets_at "$w")
    [ -n "$u" ] || continue
    full=${u%%.*}; u=$(ceil "$u"); m=${m%%.*}; m=${m:-0}; r=${r%%.*}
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
    s=0
    if [ "$m" -ge 1440 ]; then  # pace only means something for a window of a day or more
      [ $((u - gone)) -lt 10 ] || s=1; [ $((u - gone)) -lt 20 ] || s=2
    fi
    [ "$u" -lt 85 ] || s=3; [ "$full" -lt 100 ] || s=4  # only a full 100 is the limit, and only that is shown as 100
    [ "$s" -le "$step" ] || step=$s
  done < <(windows "$1")
  # Codex can say outright that a limit or a spend cap is reached, with or without a live window. That always stops.
  if grep -qE '"rate_limit_reached_type":"|"spend_control_reached":true' <<< "$1"; then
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
  if [ -n "$at" ] && [ $((now - at)) -gt 10800 ]; then report="$report  This record is $(( (now - at) / 3600 )) hours old. Codex use since then isn't counted$nl"; fi
}
advice() {
  case "$1" in
    unknown) echo "step unknown: say that Codex's usage is unknown, and ask before a Big task or a long run" ;;
    0) echo "step 0: on pace. Use the roles that were chosen" ;;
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
# The limit of the account in use is reached. From the main account, runs move to the backup account if plans.md
# names one that can be used; otherwise, and from the backup account, Codex is stopped.
out_of() {
  switched=; local why=
  if [ "$acct" = main ] && [ -n "$backup" ]; then
    why=$(backup_why)
    if [ -z "$why" ]; then
      printf 'Runs use the backup account since %s\nWhy: %s\nMain account usage record: %s\nBackup account folder: %s\nBack to the main account, only after the user says so: cx.sh account main\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$1" "${2:-none}" "$backup" 2>/dev/null > "$backupfile"
      if [ -s "$backupfile" ]; then use backup; switched=yes; return 0; fi
      why="$backupfile can't be written"
    fi
    why=". The backup account was not used: $why"
  fi
  [ "$acct" = main ] || why=" on the backup account too"
  stop_codex "$1$why" "$2"
}
moved() { echo "cx: THE MAIN ACCOUNT'S LIMIT IS REACHED. Runs now use the backup account ($backup). Tell the user in the next report. Runs go back to the main account by themselves once the reset time in its usage record has passed; before that, only on the user's word: cx.sh account main"; }
# On the backup account: may runs go back to the main account? Prints why, or nothing. It changes nothing.
# Yes when the script itself moved the runs (not the user, with cx.sh account backup) and either the main account has a
# newer usage record than at the move that shows room, or every reset time in its record passed 5 minutes ago or more.
# One try per reset time (codex-main-tried.txt): if the main account is still out, the run that finds out moves the
# runs to the backup account again, and they stay there until a later reset time or the user's word.
main_ready() {
  [ "$acct" = backup ] && [ -s "$backupfile" ] || return 0
  local saved mrd mstep mlast
  saved=$(sed -n 's/^Main account usage record: //p' "$backupfile" | head -n 1); [ -n "$saved" ] || return 0
  use main; mrd=$(reading); assess "$mrd"; mstep=$step; use backup
  mlast=$(windows "$mrd" | sed -n 's/.*"resets_at":\([0-9][0-9]*\).*/\1/p' | sort -n | tail -n 1)
  case "$mstep" in 0|1|2|3) [ "$mrd" = "$saved" ] || { echo "a newer usage record of the main account shows room again"; return 0; } ;; esac
  [ -n "$mlast" ] && [ "$mlast" -le $((now - 300)) ] && [ "$mlast" != "$(cat "$home/codex-main-tried.txt" 2>/dev/null)" ] || return 0
  echo "the main account's reset time ($(when "$mlast")) has passed"
}
# Goes back, if main_ready says so. The old record of the reached limit is passed over as after cx.sh resume: the
# run itself shows whether the main account works again.
back_to_main() {
  local why rd last; why=$(main_ready); [ -n "$why" ] || return 1
  use main; rd=$(reading); last=$(windows "$rd" | sed -n 's/.*"resets_at":\([0-9][0-9]*\).*/\1/p' | sort -n | tail -n 1)
  { printf '%s\n' "${last:-none}" > "$home/codex-main-tried.txt" && printf '%s\n' "$rd" > "$home/codex-resumed.txt" && rm -f "$backupfile"; } 2>/dev/null
  if [ -e "$backupfile" ] || [ "$(cat "$home/codex-resumed.txt" 2>/dev/null)" != "$rd" ]; then use backup; return 1; fi
  echo "cx: BACK ON THE MAIN ACCOUNT: $why. If its limit is still reached, the run that finds out moves the runs to the backup account again. Tell the user in the next report"
}
stop_codex() {
  [ -s "$stopfile" ] || printf 'Codex stopped %s\nWhy: %s\nUsage record: %s\nOnly the user restarts it. After their OK: cx.sh resume\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$1" "${2:-none}" 2>/dev/null > "$stopfile"
  rm -f "$home/codex-resumed.txt" 2>/dev/null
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
  p=$(sed -n 's/.*"plan_type":"\([^"]*\)".*/\1/p' <<< "$(reading)"); [ -z "$p" ] || echo "cx: Codex reports the ChatGPT plan as: $p"
  if [ ! -s "$home/plans.md" ]; then
    echo "cx: plans: not set. Ask the user which Claude and ChatGPT plans they have and which runs out first, let them choose the modes, then save $home/plans.md"; return 0
  fi
  bad=
  for want in 'claude_plan:' 'claude_model:' 'chatgpt_plan:' 'tighter:codex|claude|neither|unknown' 'budget:codex-first|claude-first|best value|max quality' 'lead:auto|supervisor|planner|lead' '?codex_out:ask|carry-on' '?codex_backup:'; do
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
    why=$(backup_why); [ -z "$why" ] && echo "cx: backup account: $backup. Runs use the $acct account now" || echo "cx: backup account: can't be used. $why"
  fi
  echo "cx: saved in $home/plans.md:"; cat "$home/plans.md"
}
if [ "${1:-}" = plans ]; then plans; exit 0; fi
# What a review was worth: how many findings it made and how many held up when Claude checked them. One line per review
# run in review-results.csv, with the effort and tokens runs-log.csv has for that run, so that reviews that never find
# anything real can be seen and dropped.
if [ "${1:-}" = findings ]; then
  [ $# -eq 5 ] || die "usage: cx.sh findings <run-folder> <review run's name> <findings made> <findings confirmed>"
  frun=$(cd "$2" 2>/dev/null && here) || die "no such run folder: $2"; fname=$3; task=$(basename "$frun")
  case "$fname" in ''|[.-]*|*[!A-Za-z0-9._-]*) die "not a run name: $fname" ;; esac
  grep -q '^read ' "$frun/$fname-run.txt" 2>/dev/null || die "'$fname' is not a read run in $frun"
  for v in "$4" "$5"; do case "$v" in ''|*[!0-9]*) die "the two counts must be whole numbers: findings made, then findings confirmed" ;; esac; done
  [ "$5" -le "$4" ] || die "more findings confirmed ($5) than made ($4)"
  res="$home/review-results.csv"
  [ -s "$res" ] || echo "date,task,run,effort,tokens,found,confirmed" > "$res" || die "cannot write $res"
  if tr -d '\r' < "$res" | awk -F, -v t="$task" -v r="$fname" '$2 == t && $3 == r { hit = 1 } END { exit !hit }'; then die "the findings of '$fname' are already recorded in $res"; fi
  was=$(tr -d '\r' < "$home/runs-log.csv" 2>/dev/null | awk -F, -v t="$task" -v r="$fname" '$2 == t && $3 == r { e = $5; k = $19 } END { print (e == "" ? "n/a" : e) "," (k == "" ? "n/a" : k) }')
  echo "$(date -u +%Y-%m-%dT%H:%MZ),$task,$fname,${was:-n/a,n/a},$4,$5" >> "$res" || die "cannot write $res"
  echo "cx: recorded in $res: $fname made $4 findings, $5 confirmed"; exit 0
fi
if [ "${1:-}" = resume ]; then
  [ -e "$stopfile" ] || { echo "cx: Codex was not stopped"; exit 0; }
  [ "$parser" = yes ] || die "perl with its JSON::PP module is needed to read Codex's files, and is not installed"
  rd=$(reading)
  { printf '%s\n' "$rd" > "$home/codex-resumed.txt" && [ "$(cat "$home/codex-resumed.txt")" = "$rd" ] && mv "$stopfile" "$home/codex-stopped-$(date -u +%Y%m%dT%H%M%S).md"; } 2>/dev/null
  [ ! -e "$stopfile" ] || { echo "cx: could not resume: $home can't be written. Codex is still stopped" >&2; exit 3; }
  echo "cx: Codex may run again. This is only right if the user said so after the stop"; exit 0
fi
if [ "${1:-}" = account ]; then
  why=$(backup_why)
  case "${2:-}" in
    '') if [ -z "$backup" ]; then echo "cx: account: main. plans.md names no backup account (codex_backup: <full path of a second Codex folder>)"
        elif [ -n "$why" ]; then echo "cx: account: main. The backup account can't be used: $why"
        else echo "cx: account: $acct. Backup account folder: $backup"; [ ! -s "$backupfile" ] || sed 's/^/  /' "$backupfile"; fi ;;
    main) rm -f "$backupfile" 2>/dev/null; [ ! -e "$backupfile" ] || { echo "cx: could not go back: $home can't be written. Runs still use the backup account" >&2; exit 3; }
          echo "cx: runs use the main account again. This is only right if the user said so" ;;
    backup) [ -z "$why" ] || die "the backup account can't be used: $why"
            [ -s "$backupfile" ] || printf 'Runs use the backup account since %s\nWhy: cx.sh account backup. Runs stay here until cx.sh account main\nBackup account folder: %s\nBack to the main account, only after the user says so: cx.sh account main\n' "$(date -u +%Y-%m-%dT%H:%MZ)" "$backup" 2>/dev/null > "$backupfile"
            [ -s "$backupfile" ] || die "cannot write $backupfile"
            echo "cx: runs use the backup account ($backup). This is only right if the user said so" ;;
    *) die "usage: cx.sh account [main|backup]" ;;
  esac
  exit 0
fi
if [ "${1:-}" = limits ]; then
  rd=$(reading); assess "$rd"
  [ -z "$backup" ] || echo "cx: runs use the $acct account"
  [ -z "$rd" ] || echo "cx: Codex usage, last recorded ${rd%% *} (UTC)"
  printf '%s' "$report"
  if [ "$step" = 4 ] && [ "$rd" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ]; then
    out_of "the usage record shows the limit" "$rd" || { echo "$unsaved" >&2; exit 3; }
    if [ -n "$switched" ]; then
      moved; rd=$(reading); assess "$rd"
      [ -z "$rd" ] || echo "cx: backup account usage, last recorded ${rd%% *} (UTC)"
      printf '%s' "$report"
      if [ "$step" = 4 ]; then stop_codex "the usage records of both accounts show the limit" "$rd" || { echo "$unsaved" >&2; exit 3; }; fi
    fi
  elif [ -n "$backup" ] && [ -z "$(backup_why)" ]; then
    # The other account's last record, for the user's decision. It changes nothing.
    was=$acct; s1=$step; r1=$report; [ "$acct" = main ] && use backup || use main
    rd2=$(reading); assess "$rd2"; echo "cx: the $acct account, not in use${rd2:+, last recorded ${rd2%% *} (UTC)}"; printf '%s' "$report"
    use "$was"; step=$s1; report=$r1
    why=$(main_ready); assess "$rd"; [ -z "$why" ] || echo "cx: $why: the next run goes back to the main account"
  fi
  if [ -e "$stopfile" ]; then stopped; else echo "cx: $(advice "$step" "$rd")"; fi
  exit 0
fi
# restart-check: would a restart cut off a Codex run? It reads the run folders and the list of processes, and starts,
# stops and changes nothing. A run is open while it has a -run.txt and no -exit.txt. An open run that a Codex process
# is still working on is in progress; an open run that nothing is working on was cut off earlier.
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
  elif [ "$listed" = no ]; then echo "cx: restart: PROBABLY SAFE for Codex. No run in $home/runs is inside its time limit, but the processes on this computer could not be listed, so a Codex run started another way would not be seen."
  else echo "cx: restart: SAFE for Codex. No Codex run is in progress."; fi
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
    why=$(backup_why); [ -z "$why" ] || die "the backup account can't be used: $why"
    was=$acct; [ "$acct" = main ] && use backup || use main
    other=$(signed_in 2>&1) || die "the $acct account: ${other#cx: }"
    use "$was"; echo "cx: both accounts are signed in with ChatGPT. Runs use the $acct account; the backup account's folder is $backup"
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
under "$run" "$home/runs" || under "$run" "$homel/runs" || die "run folder must be under $home/runs: $run"
for f in .jsonl .md -stderr.txt -exit.txt -run.txt; do [ ! -e "$run/$name$f" ] || die "'$name' was already used in this run folder: pick a new name"; done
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
back_to_main >&2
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
         [ -n "$session" ] || die "fix needs the build's session id"
         mine=no
         # The session must be the one a build in this worktree started, not an id that only appears in its output.
         for f in "$run"/*-run.txt; do
           [ "$(cat "$f" 2>/dev/null)" = "build $work" ] && js events "${f%-run.txt}.jsonl" | grep -qxF "thread $session" && mine=yes
         done
         [ "$mine" = yes ] || die "session $session did not build in this worktree"
         # A session lives in the folder of the account that ran it, so the other account can't resume it.
         if [ -n "$backup" ]; then
           [ "$acct" = main ] && elsewhere=$backup || elsewhere=$main_home
           here_too=$(find "$sessions/" "${sessions%/sessions}/archived_sessions/" -name "rollout-*$session*" 2>/dev/null | head -n 1)
           there=$(find "$elsewhere/sessions/" "$elsewhere/archived_sessions/" -name "rollout-*$session*" 2>/dev/null | head -n 1)
           [ -z "$there" ] || [ -n "$here_too" ] || die "session $session was run on the other account, and runs use the $acct account now, so it can't be resumed. Give the fix as a build run with a brief that names the review's findings, and count it as a fix round"
         fi
         [ "$(rounds '*' fix)" -lt "$allowed" ] || over "$allowed fix rounds" ;;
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
if [ -e "$stopfile" ]; then stopped >&2; exit 3; fi
probe=$(mktemp "$home/.cx-write.XXXXXX" 2>/dev/null) && rm -f "$probe" || die "cannot write in $home, so a reached limit could not be saved: fix that before any Codex run"
for try in 1 2; do
  before=$(reading); assess "$before"
  [ "$step" = 4 ] && [ "$before" != "$(cat "$home/codex-resumed.txt" 2>/dev/null)" ] || break
  out_of "the usage record showed the limit before the run '$name'" "$before" || { echo "$unsaved" >&2; exit 3; }
  [ -n "$switched" ] || { stopped >&2; exit 3; }
  moved >&2
done
ran=$acct; rs=$sessions  # the account this run uses, and its session files
if [ "$step" = 3 ] && [ "${CX_LOW_OK:-}" != "$(basename "$run")" ]; then
  printf '%s' "$report" >&2
  die "85% or more of Codex's allowance is used: tell the user the number and the reset time, and wait for their answer. With their OK for this task, put CX_LOW_OK=$(basename "$run") in front"
fi
week_before=$(used "$before" 10080); five_before=$(used "$before" 300)
signed_in
echo "$mode $work" > "$run/$name-run.txt" && [ -s "$run/$name-run.txt" ] || die "cannot write $run/$name-run.txt, so this round could not be counted"
started=$(date +%s); rc=0
cd -P . 2>/dev/null
limited "$limit" "$codex" "$@" --json -o "$out/$name.md" - < "$brief" > "$out/$name.jsonl" 2> "$out/$name-stderr.txt" || rc=$?
echo "$rc" > "$run/$name-exit.txt"
ev=$(js events "$run/$name.jsonl")
done=no; grep -qx 'turn completed' <<< "$ev" && done=yes
[ -s "$run/$name.md" ] || done=no  # no answer, nothing to show
sid=$(sed -n 's/^thread //p' <<< "$ev" | head -n 1)
now=$(date +%s); after=$(reading); assess "$after"
result=failed; [ "$rc" -eq 0 ] && [ "$done" = yes ] && result=ok
# Only this run's own error events count, and only Codex's real limit messages: its answer may talk about limits too.
# A reached limit is known in two ways. First, how Codex itself classed the failed turn in this session's own file,
# which also covers a spend limit worded by a workspace's administrator. Second, Codex's own limit messages in this
# run's error events, wherever they stand in the message: Codex can put "Error running remote compact task:" in front.
# Another error may mention a quota or credits too, so only these exact wordings count.
class=; [ "$done" = yes ] || [ -z "$sid" ] || class=$(find "$sessions/" "${sessions%/sessions}/archived_sessions/" -name "rollout-*$sid*.jsonl" 2>/dev/null | js stopinfo "$started" | head -n 1)
if [ "$done" = no ] && { [ -n "$class" ] || grep -qE "^error .*(You.{1,3}ve hit your usage limit|Your workspace is out of credits\.|You hit your spend cap |Quota exceeded\. Check your plan and billing details\.|Your API .* has reached its spend limit\.|You.{1,3}ve reached your spend limit\.)" <<< "$ev"; }; then
  result=limit; out_of "the run '$name' hit Codex's limit" "$after"
elif [ "$step" = 4 ] && [ "$after" != "$before" ]; then out_of "the usage record showed the limit after the run '$name'" "$after"; fi
[ "$ran" = "$acct" ] || switched=yes
log="$home/runs-log.csv"; head="date,task,run,mode,effort,model,minutes,exit,finished,result,week_before,week_after,5h_before,5h_after,tighter,budget,lead,session,tokens,claude,account"
# A log from before the tokens, the claude or the account column gets it now, with n/a for the runs already there.
for col in tokens claude account; do
  [ -s "$log" ] || break; was=$(head -n 1 "$log" | tr -d '\r')
  case "$head" in "$was,$col"|"$was,$col,"*) { tr -d '\r' < "$log" | sed "1s/\$/,$col/; 2,\$s/\$/,n\\/a/" > "$log.new" && mv "$log.new" "$log"; } 2>/dev/null || rm -f "$log.new" ;; esac
done
tokens=; [ -z "$sid" ] || [ "$parser" != yes ] || tokens=$(find "$rs/" "${rs%/sessions}/archived_sessions/" -name "rollout-*$sid*.jsonl" 2>/dev/null | js tokens "$started" | head -n 1)
# A log that a newer version gave more columns is kept: this run's line gets n/a in them. Only a log with an
# unrelated header is set aside.
more=
if [ -s "$log" ]; then
  was=$(head -n 1 "$log" | tr -d '\r')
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
    { { echo "$head"; { tail -n +2 "$log"; tail -n +2 "$old" | sed "s|\$|$pad|"; } | tr -d '\r' | grep . | LC_ALL=C sort -s -t, -k1,1; } > "$log.new" &&
      mv "$log.new" "$log" && rm -f "$old"; } 2>/dev/null || rm -f "$log.new"
  done
fi
flat() { tr ',\r\n' '   ' <<< "$1" | sed 's/ *$//'; }
echo "$(date -u +%Y-%m-%dT%H:%MZ),$(flat "$(basename "$run")"),$name,$mode,$effort,$(flat "$model"),$(( (now - started + 30) / 60 )),$rc,$done,$result,$week_before,$(used "$after" 10080),$five_before,$(used "$after" 300),$(flat "$(plan tighter)"),$(flat "${CX_BUDGET:-$(plan budget)}"),$(flat "${CX_LEAD:-$(plan lead)}"),$sid,${tokens:-n/a},$(flat "${CX_CLAUDE:-n/a}"),$ran$more" >> "$log" ||
  echo "cx: could not write $log" >&2
echo "exit=$rc finished=$done effort=$effort session=$sid week=$week_before->$(used "$after" 10080) tokens=${tokens:-n/a}"
# Once Codex is stopped, only the stop is said: the usage step's advice would contradict it.
[ -n "$unsaved" ] || [ -e "$stopfile" ] || [ "$ran" != "$acct" ] || echo "cx: $(advice "$step" "$after")"
# A run that finished its work keeps its good result, also when Codex is stopped or the stop could not be saved.
if [ -n "$unsaved" ]; then echo "$unsaved" >&2; [ "$result" = ok ] || exit 3
elif [ -e "$stopfile" ]; then stopped >&2; [ "$result" = ok ] || exit 3
elif [ "$ran" != "$acct" ]; then
  moved >&2
  [ "$result" = ok ] || { echo "cx: the run '$name' did not finish. Start it again under a new name; it then runs on the backup account. A fix run can't resume its session there: give the fix as a build run" >&2; exit 4; }
fi
[ "$result" = ok ]
