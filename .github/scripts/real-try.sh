#!/usr/bin/env bash
# Compare trusted revisions on this computer. Results can contain private project data.
set -uo pipefail
umask 077
unset CDPATH CLAUDE_ENV_FILE CODEX_HANDOFF_WORKTREES
export GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 GH_NO_UPDATE_NOTIFIER=1 DISABLE_AUTOUPDATER=1
die() { echo "real-try: $*" >&2; exit 2; }
usage() { die 'usage: real-try.sh <plugin> [<new>] [<old>] [--in <folder>]'; }
plugin=${1:-}
case "$plugin" in
  daily-review)
    records=${DAILY_REVIEW_HOME:-$HOME/daily-review}
    entry=dr.sh
    commands=(status pending weekly collect hooks/session-line.sh tools)
    case "${DAILY_REVIEW_PROJECT:-}" in .|..|*/*|*\\*) die "invalid DAILY_REVIEW_PROJECT" ;; esac ;;
  codex-handoff)
    records=${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}
    entry=cx.sh
    commands=(plans account findings restart-check hooks/session-line.sh limits) ;;
  *) die "expected daily-review or codex-handoff" ;;
esac
shift
project=.
refs=()
while [ $# -gt 0 ]; do
  case "$1" in
    --in) [ $# -ge 2 ] || usage; project=$2; shift ;;
    -*) usage ;;
    *) refs+=("$1") ;;
  esac
  shift
done
[ "${#refs[@]}" -le 2 ] || usage
new=${refs[0]:-checkout}
old=${refs[1]:-}
repo=$(cd -P "$(dirname "$0")/../.." && pwd -P) || die "cannot find repository"
project=$(cd -P -- "$project" && pwd -P) || die "cannot open project"
records=$(cd -P -- "$records" && pwd -P) || die "cannot open $plugin records"
if [ -z "$old" ]; then
  old=$(git -C "$repo" tag --list "$plugin-v[0-9]*" --sort=-version:refname |
    awk '/-v[0-9]+\.[0-9]+\.[0-9]+$/ && !found { print; found=1 }') || die "cannot list tags"
  [ -n "$old" ] || die "no local release tag for $plugin"
fi

# Resolve the existing prefix before mkdir, retaining missing components so
# even an as-yet uncreated Claude or Codex home is protected.
resolved() {
  local p=$1 tail=
  if command -v cygpath >/dev/null; then p=$(cygpath -ua -- "$p") || return 1; fi
  case "$p" in /*) ;; *) p=$PWD/$p ;; esac
  while [ ! -d "$p" ]; do
    case "$p" in */..|'') return 1 ;; */.|*/) ;; *) tail=/${p##*/}$tail ;; esac
    p=${p%/*}; p=${p:-/}
  done
  p=$(cd -P "$p" && pwd -P) || return 1
  printf '%s\n' "${p%/}${tail:-/}"
}
base=$(resolved "${REAL_TRY_OUT:-${TMPDIR:-/tmp}}") || die "bad results folder"
common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir) || die "cannot find Git directory"
trees=("$repo" "$common")
listed=no
while IFS= read -r -d '' field; do
  case "$field" in 'worktree '*) trees+=("${field#worktree }") ;; done) listed=yes ;; esac
done < <(git -C "$repo" worktree list --porcelain -z && printf 'done\0')
[ "$listed" = yes ] || die "cannot list worktrees"
homes=("$records" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" "${CODEX_HOME:-$HOME/.codex}")
case "$OSTYPE" in msys*|cygwin*|darwin*) shopt -s nocasematch ;; esac
for protected in "${homes[@]}"; do
  path=$(resolved "$protected") || die "cannot resolve protected folder"
  case "$base/" in "${path%/}/"*) die "results must be outside the records" ;; esac
done
shopt -u nocasematch
# Also compare directory identities for aliases, including Windows junctions.
parent=${base%/}; parent=${parent:-/}
while :; do
  for tree in "${trees[@]}"; do
    [ ! "$parent" -ef "$tree" ] || die "results must be outside the repository"
  done
  for protected in "${homes[@]}"; do
    [ ! "$parent" -ef "$protected" ] || die "results must be outside the records"
  done
  [ "$parent" != / ] || break
  parent=${parent%/*}; parent=${parent:-/}
done
base=$(mkdir -p "$base" && cd -P "$base" && pwd -P) || die "cannot create results parent"
out=$(mktemp -d "$base/real-try.XXXXXXXX") || die "cannot create results"
echo "Results (private): $out"
work=$out/copies
trap 'rm -rf -- "$work" || exit 2' EXIT
trap 'exit 2' HUP INT TERM
mkdir "$work" "$work/old" "$work/new" || die "cannot create copies"
native=$work
if command -v cygpath >/dev/null; then native=$(cygpath -m "$work") || die "cannot convert path"; fi
note() { printf '%s\n' "$*" | tee -a "$out/summary" || die "cannot save summary"; }
note "$plugin: old $old, new $new"
for side in old new; do
  ref=${!side}
  dest=$work/$side
  if [ "$side" = new ] && [ "$ref" = checkout ]; then
    mkdir "$dest/plugins" && cp -RP "$repo/plugins/$plugin" "$dest/plugins/" || die "cannot copy checkout"
  else
    rev=$(git -C "$repo" rev-parse --verify --end-of-options "$ref^{commit}") || die "unknown revision: $ref"
    git -C "$repo" archive "$rev" "plugins/$plugin" | tar -xf - -C "$dest" || die "cannot extract $ref"
  fi
  for file in "skills/$plugin/$entry" hooks/session-line.sh; do
    [ -f "$dest/plugins/$plugin/$file" ] && [ -r "$dest/plugins/$plugin/$file" ] || die "$ref lacks $file"
  done
done

# A single snapshot feeds both sides. Never recreate links into the live data.
# dr writes facts, sessions/environment/metrics.new and _shared/tools* (including
# tools-told in the hook). cx creates runs and worktrees and can write week,
# reset, account, stop and lock files. cx.sh check is left out: it needs the real
# sign-in, and starting Codex writes to its folder.
manifest() {
  perl -MTime::HiRes=stat -e '
    chdir shift or die $!;
    sub files {
      my ($dir, $prefix) = @_;
      opendir my $d, $dir or die $!;
      for (sort readdir $d) {
        next if /^\.\.?$/;
        my $p = "$prefix$_";
        next if -l $p;
        if (-f $p) {
          my @s = stat $p or die "$p: $!";
          printf "%s\t%d\t%.6f\n", $p, @s[7,9];
        } elsif (!$prefix && $ARGV[0] eq "daily-review" && -d $p) {
          files($p, "$p/");
        }
      }
    }
    files(".", "");' "$records" "$plugin"
}
manifest > "$out/before" || die "cannot record file sizes and times"
perl -MFile::Copy=copy -MFile::Path=make_path -MFile::Basename=dirname - "$plugin" "$records" "$work/old/home" <<'COPY' | tee -a "$out/summary" || die "cannot copy records"
use strict;
use warnings;
use Time::HiRes ();
my ($plugin, $src, $to) = @ARGV;
chdir $src or die $!;
sub entries {
  my ($dir) = @_;
  return () if -l $dir || !-d $dir;
  opendir my $d, $dir or die "$dir: $!";
  return grep { !/^\.\.?$/ } readdir $d;
}
sub take {
  my ($p, $limit) = @_;
  return if -l $p || !-f $p;
  my @s = stat $p or die "$p: $!";
  if ($s[7] > $limit) { print "Left out large file: $p ($s[7] bytes)\n"; return }
  make_path(dirname("$to/$p"));
  copy($p, "$to/$p") or die "$p: $!";
  utime $s[8], $s[9], "$to/$p" or die "$p: $!";
}
make_path($to);
my $max = 16 * 1024 * 1024;
for my $p (entries(".")) {
  if (-l $p) { print "Left out link: $p\n"; next }
  if (-f $p) { take($p, $max); next }
  next unless $plugin eq "daily-review" && -d $p;
  # No old reports, file backups or proposed edits are needed.
  for my $f (entries($p)) {
    next if $p eq "_shared" && $f =~ /^tools-.*\.md$/;
    take("$p/$f", $max);
  }
  make_path("$to/$p/facts") if !-l "$p/facts" && -d "$p/facts";
  for my $dir ("$p/open", "$p/pending") {
    for my $id (entries($dir)) {
      take("$dir/$id/change.md", $max) unless -l "$dir/$id";
    }
  }
}
if ($plugin eq "codex-handoff") {
  my %time;
  for (entries("runs")) {
    next if /^\./ || -l "runs/$_" || !-d "runs/$_";
    $time{$_} = (stat "runs/$_")[9];
  }
  my @tasks = sort { $time{$b} <=> $time{$a} || $b cmp $a } keys %time;
  my $left = @tasks > 40 ? @tasks - 40 : 0;
  splice @tasks, 40 if $left;
  # Apply the run cap across the selected tasks by start time, as read by
  # restart-check. Neither directory order nor the run name implies recency.
  my %started;
  for my $t (@tasks) {
    for (entries("runs/$t")) {
      next unless /^(.+)-run\.txt$/;
      my $p = "runs/$t/$1";
      next if -l "$p-run.txt" || !-f "$p-run.txt";
      $started{$p} = (Time::HiRes::stat("$p-run.txt"))[9];
    }
  }
  my @runs = sort { $started{$b} <=> $started{$a} || $b cmp $a } keys %started;
  my $count = @runs;
  splice @runs, 200 if $count > 200;
  for my $p (@runs) {
    take("$p-run.txt", 65536);
    take("$p-exit.txt", 65536);
    # restart-check stats the last output but does not read its contents.
    if (-f "$to/$p-run.txt" && !-l "$p.jsonl" && -f "$p.jsonl") {
      my $m = (stat "$p.jsonl")[9];
      open my $f, ">", "$to/$p.jsonl" or die $!;
      close $f;
      utime $m, $m, "$to/$p.jsonl" or die $!;
    }
  }
  print "Runs: newest ", scalar @tasks, " folders, left out $left older folders, ",
    ($count > 200 ? $count-200 : 0), " extra runs and all content except run/exit markers (output times only). Worktrees omitted.\n";
}
COPY
cp -Rp "$work/old/home" "$work/new/home" || die "cannot duplicate records"

# macOS has Perl but may not have GNU timeout. Stop the whole command group.
if timeout --version 2>/dev/null | grep -q GNU; then
  limited() { timeout -k 5 120 "$@"; }
else
  limited() {
    perl -e '
      my $p = fork; defined $p or die $!;
      if (!$p) { setpgrp(0,0) or die $!; exec @ARGV or die $! }
      $SIG{ALRM} = sub { kill "TERM", -$p; sleep 5; kill "KILL", -$p; exit 124 };
      alarm 120; waitpid $p, 0; exit($? & 127 ? 128+($? & 127) : $? >> 8)' "$@"
  }
fi
run_one() (
  side=$1
  dir=$work/$side
  code=$dir/plugins/$plugin
  if [ "$plugin" = daily-review ]; then export DAILY_REVIEW_HOME="$dir/home"
  else export CODEX_HANDOFF_HOME="$dir/home"; fi
  # collect asks codex for its version, and even that writes to Codex's folder.
  if [ "$command" = collect ]; then export CODEX_HOME="$dir/codex"; mkdir "$CODEX_HOME" || exit 2; fi
  cd "$project" || exit 2
  if [ "$command" = hooks/session-line.sh ]; then set -- "$code/$command"
  else set -- "$code/skills/$plugin/$entry" "$command"; fi
  limited bash "$@" </dev/null > "$dir/raw" 2>&1
  echo "$?" > "$dir/status" || exit 2
  # cx uses native Windows paths, dr and the hooks can use shell paths.
  ROOT="$dir" NATIVE="$native/$side" perl -pe '
    s/\r$//;
    s{\Q$ENV{ROOT}\E|\Q$ENV{NATIVE}\E}{<copy>}g;
    s/\b(?:\d{4}-\d\d-\d\d[T ])?\d\d?:\d\d(?::\d\d(?:\.\d+)?)?Z?\b/<time>/g;
    s/\b\d+(?:\.\d+)?\s*(?:seconds?|secs?|s)\b/<seconds>/gi;
    s/\b\d+ min (ago|more)\b/<minutes> $1/g;
  ' "$dir/raw" > "$out/$name.$side"
)
# A warning is new when no old line has its words: other counts, or another place, are not new.
new_warning() {
  awk '{ line = tolower($0); gsub(/[0-9]+/, "N", line) }
    FILENAME == ARGV[1] { old[line]=1; next }
    line in old { next }
    { gsub(/no failed( or cancelled)? (job|step)s? reported/, "", line) }
    line ~ /(^|[^a-z])(unavailable|unreadable|missing|failed|not read:|could not (be )?read|cannot (be )?read)([^a-z]|$)/ { bad=1 }
    END { print bad+0 }' "$@"
}
result=0
for command in "${commands[@]}"; do
  name=${command##*/}
  run_one old & pid=$!
  run_one new; rc=$?
  wait "$pid" && [ "$rc" = 0 ] || die "cannot capture $command"
  a=$(cat "$work/old/status") && b=$(cat "$work/new/status") || die "cannot read exit codes"
  before=$out/$name.old; after=$out/$name.new
  change=0
  diff -u -L old -L new "$before" "$after" > "$out/$name.diff" || change=$?
  [ "$change" -le 1 ] || die "cannot compare $command"
  verdict=SAME; detail=
  if [ "$a" != 0 ] && [ "$b" != 0 ]; then
    detail="; error in both"
  elif [ "$b" != 0 ]; then verdict=WORSE
  elif [ "$change" = 1 ] || [ "$a" != 0 ]; then
    verdict=DIFFERENT
    warning=$(new_warning "$before" "$after") || die "cannot compare warnings"
    if [ "$warning" = 1 ]; then verdict=WORSE; fi
  fi
  case "$a" in 124|137) detail="$detail; old timed out" ;; esac
  case "$b" in 124|137) detail="$detail; new timed out" ;; esac
  note "$command: $verdict (old $a, new $b$detail)"
  [ "$verdict" != WORSE ] || result=1
  if [ "$verdict" != SAME ]; then cat "$out/$name.diff"; fi
done
manifest > "$out/after" || die "cannot recheck file sizes and times"
awk -F '\t' 'FILENAME == ARGV[1] { old[$1]=$0; next }
  old[$1]!=$0 { print $1 ": changed meanwhile" }
  { delete old[$1] }
  END { for (f in old) print f ": changed meanwhile" }' "$out/before" "$out/after" |
  tee -a "$out/summary" || die "cannot compare record metadata"
exit "$result"
