#!/usr/bin/env bash
# daily-review: the records and the approval gate behind the daily review. No model runs here.
# Usage: dr.sh init                                  set this project up
#        dr.sh status                                one screen: where things are kept and what waits
#        dr.sh collect                               gather the facts since the last review, print them and save them
#        dr.sh note "<text>"                         record a correction or a dead end at the moment it happens
#        dr.sh decision "<what>" "<why>"             record a decision when it is made
#        dr.sh lesson "<text>"                       keep a lesson of today's review
#        dr.sh idea "<text>" | idea drop <number>    keep a lesson that got no change today for a later day, or take one off
#        dr.sh stuck "<job>" unclear|no-check|model "<what failed, and what would show it is right>" [<model that tried it>]
#                                                    keep a job that AI could not finish, to try again later
#        dr.sh stuck drop <number>                   take a job off that list, once it is done or no longer wanted
#        dr.sh propose <kind> "<title>" [file...]    stage one change (kind: check, default, skill, rule, other)
#        dr.sh pending                               list the changes that wait for the user
#        dr.sh diff <id>                             show a staged change
#        dr.sh approve <id>                          apply a staged change (only after the user's yes)
#        dr.sh approve <id> --in <folder>            the same, written into another checkout of the project (a worktree)
#        dr.sh reject <id> ["<why>"]                 drop a staged change
#        dr.sh close <id> done|dropped "<evidence>"  finish an applied change once it is proven in effect, or give it up
#        dr.sh undo <id> "<why>"                     take an applied change back: the files return to what they were
#        dr.sh record <lessons kept> <id|none>       mark today's review as done
#        dr.sh weekly                                the last seven days in numbers
#        dr.sh tools                                 connectors, plugins and skills no chat on this computer used
# Where it keeps things: $DAILY_REVIEW_HOME/<project>, by default ~/daily-review/<project>, outside the project so
# that nothing lands in a public repository. <project> is the folder name of the project (the top of the Git
# repository, or the current folder when there is no Git), or DAILY_REVIEW_PROJECT when set.
# It writes inside that folder only. The one exception is `approve`, which copies the staged files to their places.
set -u
shopt -u dotglob  # Hidden directories are matched separately.
die() { echo "daily-review: $1" >&2; exit 2; }
flat() { printf '%s' "$1" | tr '\r\n,' '   '; }   # for a field of a CSV line
text() { printf '%s' "$1" | tr '\r\n' '  '; }
when() { date -u -d "@$1" "+$2" 2>/dev/null || date -u -r "$1" "+$2"; }
# macOS has no timeout command: Perl's alarm stops a hung call there.
limit() { if command -v timeout > /dev/null 2>&1; then timeout "$@"; else perl -e 'alarm shift; exec @ARGV' "$@"; fi; }
now=$(date -u +%s); today=$(date -u +%Y-%m-%d)

isgit=1
root=$(git rev-parse --show-toplevel 2>/dev/null) || { isgit=0; root=$(pwd -P); }
case "$root" in ?:*) root=$(cd "$root" && pwd) ;; esac
repo=$root
skip=(-name .git -o -name node_modules)
# Collect skips all child repositories. Only a project outside Git can adopt its sole child.
if [ "$isgit" = 0 ] || [ "${1:-}" = collect ]; then
  k=0
  for dir in "$root"/*/ "$root"/.[!.]*/ "$root"/..?*/; do
    case "$dir" in "$root/.git/"|"$root/node_modules/") continue ;; esac
    [ -e "${dir}.git" ] || continue
    k=$((k + 1)); candidate=${dir%/}
    # find -path takes a pattern.
    child=${candidate##*/}; child=${child//\\/\\\\}; child=${child//\[/\\[}; child=${child//\*/\\*}; child=${child//\?/\\?}
    skip+=(-o -path "./$child")
  done
  if [ "$isgit" = 0 ] && [ "$k" = 1 ]; then isgit=1; repo=$candidate; fi
fi
project=${DAILY_REVIEW_PROJECT:-$(basename "$root")}
case "$project" in ''|.|..|_shared|*/*|*\\*) die "the project name '$project' cannot be used as a folder name. Set DAILY_REVIEW_PROJECT." ;; esac
home=${DAILY_REVIEW_HOME:-$HOME/daily-review}; home=${home%/}; D="$home/$project"
cmd=${1:-}; [ $# -gt 0 ] && shift

plugin_list() {
  local err rc
  # Send the list to the caller on fd 3 and inspect only stderr, even on success.
  err=$(limit 30 claude plugin list "$@" </dev/null 2>&1 >&3) || {
    rc=$?
    printf '%s\n' "$err"  # Keep the diagnostic for the legacy option check.
    return "$rc"
  }
  [ -z "$err" ] || perl -CS -ne '
    s/\e\[[0-9;:?]*[A-Za-z]//g; tr/\r/\n/;
    exit 1 if /^[\s\p{P}\p{S}\p{M}]*error\b/im;
  ' <<< "$err"
} 3>&1
read_plugins() { # Set installed to tab-separated id, folder, on/off and optional version. [] is a success.
  local raw
  installed=; legacy=
  command -v claude > /dev/null 2>&1 || return 1
  raw=$(plugin_list --json) || {
    # A failed call can print plausible rows. Only an explicit option error warrants a text retry.
    case $? in 124|142) return 1 ;; esac
    case "$raw" in
      *"unknown option"*--json*|*"unrecognized option"*--json*|*"unsupported option"*--json*) legacy=yes; return 0 ;;
    esac
    return 1
  }
  installed=$(perl -0777 -MJSON::PP -e '
    binmode STDOUT, ":utf8";
    my $all = decode_json(scalar <STDIN>);
    exit 1 unless ref $all eq "ARRAY";
    for my $p (@$all) {
      exit 1 unless ref $p eq "HASH" && JSON::PP::is_bool($p->{enabled});
      my ($id, $path, $v) = ($p->{id}, $p->{installPath}, $p->{version} // "");
      exit 1 if ref $id || $id !~ /^[^\s:@\0]+@[^\s:@\0]+\z/;
      # Built-in plugins have no folder, and a synced one can have an empty one. A supplied path must be a string.
      $path //= "";
      exit 1 if encode_json([$path]) !~ /^\["/ || $path =~ /[\t\r\n\0]/;
      exit 1 if ref $v || $v =~ /[\s\0]/;
      print join("\t", $id, $path, ($p->{enabled} ? "on" : "off"), $v), "\n";
    }' <<< "$raw" 2>/dev/null) || { installed=; return 1; }
}
tool_plugins() { # tools.pl uses the short name, folder and state, once per installation.
  awk -F'\t' 'NF { sub(/@.*/, "", $1); print $1 "\t" $2 "\t" $3 }' <<< "$installed"
}
plugin_versions() {
  local listing=
  if [ "$legacy" ] || grep -q $'\t$' <<< "$installed"; then
    listing=$(plugin_list) || return 1
  fi
  # Match by full id, regardless of the display mark. Text must account for every missing version.
  awk -v legacy="$legacy" '
    NR == FNR {
      if (NF) {
        split($0, row, "\t")
        count[row[1]]++
        if (row[4] == "") need[row[1]] = 1
        else versions[row[1] ": " row[4]] = 1
      }
      next
    }
    { sub(/\r$/, "") }
    !NF || /^Installed plugins:$/ { next }
    /^No plugins installed\.?$/ { empty = 1; next }
    !/:/ && $NF ~ /^[^@ ]+@[^@ ]+$/ {
      if (name != "") bad = 1
      name = $NF; next
    }
    $1 == "Version:" {
      if (name == "" || NF != 2) bad = 1
      if (legacy || (name in need)) { versions[name ": " $2] = 1; found[name]++ }
      name = ""; next
    }
    /^[[:space:]]+(Scope|Status|Path|Install path|Installed at|Source|Marketplace):/ { next }
    { bad = 1 }
    END {
      if (bad || name != "") exit 1
      # Count installations before collapsing identical versions into one review row.
      for (id in need) if (found[id] != count[id]) exit 1
      for (v in versions) {
        if (empty) exit 1
        print "plugin " v
        any = 1
      }
      if (legacy && !any && !empty) exit 1
    }' <(printf '%s\n' "$installed") - <<< "$listing"
}
run_jobs() { # First line is the outcome. The rest describes the jobs and steps.
  local jobs
  jobs=$(cd "$repo" && GH_PROMPT_DISABLED=1 limit 10 gh run view "$1" --json jobs </dev/null) || {
    local status=$?
    echo unknown
    case $status in
      124|142) echo "  - Reading job details timed out." ;;
      *) echo "  - Could not read job details." ;;
    esac
    return
  }
  perl -0777 -MJSON::PP -e '
    binmode STDOUT, ":utf8";
    my $jobs = decode_json(scalar <STDIN>)->{jobs};
    exit 1 unless ref $jobs eq "ARRAY";
    my (@failed, @cancelled);
    my $complete = 1;
    for my $job (@$jobs) {
      if (ref $job ne "HASH") { $complete = 0; next }
      my $name = $job->{name} // "Unnamed job";
      my $result = $job->{conclusion} // "";
      next if $result =~ /^(success|skipped|neutral)$/;
      if ($result eq "cancelled") { push @cancelled, "$name cancelled"; next }
      if ($result ne "failure") { $complete = 0; next }
      my $steps = ref $job->{steps} eq "ARRAY" ? $job->{steps} : [];
      my @steps = map { $_->{name} } grep { ref $_ eq "HASH" && $_->{conclusion} eq "failure" } @$steps;
      push @failed, "$name failed" . (@steps ? ": " . join(", ", @steps) : " (no failed step reported)");
    }
    print @failed ? "failed\n" : @cancelled && $complete ? "cancelled\n" : "unknown\n";
    my @lines = @failed ? @failed : @cancelled;
    print "  - No failed or cancelled job reported.\n" unless @lines;
    for (@lines) {
      s/[\r\n]/ /g; print "  - $_\n";
    }' <<< "$jobs" || printf 'unknown\n  - Could not read job details.\n'
}
newest_model() { # the Claude model of the newest chat on this computer, or nothing
  local f; f=$(find "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects" -maxdepth 2 -name '*.jsonl' -mtime -7 -exec ls -t {} + 2>/dev/null | head -1)
  [ -z "$f" ] || tail -c 3000000 "$f" | grep -oE '"model":"claude-[^"]*"' | tail -1 | cut -d'"' -f4
}
setup_done() { [ -f "$D/project-root" ]; }
need_setup() {
  setup_done || die "this project is not set up yet. Run: dr.sh init"
  was=$(cat "$D/project-root")
  [ "$was" = "$root" ] || die "$D belongs to the project at $was, not to $root. Two projects share the folder name '$project': set DAILY_REVIEW_PROJECT to another name for this one."
}
event() { echo "$(date -u +%Y-%m-%dT%H:%MZ),$1,$2,$(flat "$3"),$(flat "$4")" >> "$D/history.csv" || die "cannot write $D/history.csv"; }
field() { sed -n "s/^$2: *//p" "$1/change.md" 2>/dev/null | head -1; }
age() { d=$(field "$1" "$2"); s=$(date -u -d "${d}T00:00:00Z" +%s 2>/dev/null || date -j -u -f '%Y-%m-%d %H:%M:%S' "$d 00:00:00" +%s 2>/dev/null) || s=$now; echo $(( (now - s) / 86400 )); }
list() { # list <folder> <date field>: one line per change
  found=0
  for c in "$D/$1"/*/; do
    [ -f "$c/change.md" ] || continue; found=1; c=${c%/}
    a=$(age "$c" "$2"); old=; [ "$1" = open ] && [ "$a" -gt 7 ] && old="  OLDER THAN 7 DAYS: close it as done or dropped"
    echo "- $(basename "$c") [$(field "$c" kind)] $(field "$c" title) ($a days)$old"
  done
  [ "$found" = 1 ] || echo "- none"
}
in_project() { # in_project <path>: the path from the project folder down, or nothing for a file outside it
  # Folders are compared as folders, not as text: Windows writes one folder as D:/Projects, d:/projects and /d/Projects.
  local p=$1 rel=""
  case "$p" in ?:*) p=${p//\\//} ;; esac
  while :; do
    case "$p" in */*) ;; *) return 0 ;; esac
    rel="${p##*/}${rel:+/$rel}"; p=${p%/*}
    [ -n "$p" ] || return 0
    [ ! "$p" -ef "$root" ] || { printf '%s\n' "$rel"; return 0; }
  done
}
check_list() { # Each numbered copy must have exactly one complete line, even the last one.
  local n=0 row path copy dir k bad="missing or damaged targets for $id, so nothing was applied. Reject it and stage it again."
  [ -f "$C/targets" ] && [ -d "$C/new" ] && [ -d "$C/base" ] && targets=$(cat "$C/targets") || die "$bad"
  if [ -s "$C/targets" ]; then
    # Command substitution strips final newlines. Put back exactly one and check every byte.
    printf '%s\n' "$targets" | cmp -s - "$C/targets" || die "$bad"
    while IFS= read -r row; do
      n=$((n + 1)); path=${row#*$'\t'}
      [ "$row" = "$n"$'\t'"$path" ] && [ -f "$C/new/$n" ] || die "$bad"
      case "$path" in *$'\t'*|*$'\r'*) die "$bad" ;; /*|[a-zA-Z]:[\\/]*) ;; *) die "$bad" ;; esac
    done <<< "$targets"
  else
    for dir in "$C/new" "$C/base"; do
      copy=$(ls -A "$dir") && [ -z "$copy" ] || die "$bad"
    done
  fi
  for copy in "$C"/{new,base}/[0-9]*; do
    k=${copy##*/}; k=${k%.absent}
    case "$k" in *[!0-9]*) continue ;; esac
    [ "$k" -ge 1 ] && [ "$k" -le "$n" ] || die "$bad"
  done
}
real() { # the real place of a folder. Below a Windows junction to another drive, pwd -P keeps the link's path,
  # and so does realpath when it is given "." there. It needs the path itself.
  case "$OSTYPE" in cygwin*|msys*) realpath -e -- "$1/" ;; *) (cd -P "$1/" && pwd -P) ;; esac
}
add_target() { # Keep the spelling for undo, but compare the files as resolved, including new files.
  local p=$1 link dir name part j
  case "$OSTYPE:$p" in cygwin*|msys*|*:?:*) p=${p//\\//} ;; esac
  case "$p" in */|*/.|*/..) die "invalid targets: $1 does not name a file" ;; esac
  # cd -P follows folder links. Follow a link on the file itself first.
  while [ -L "$p" ]; do
    [ -e "$p" ] && link=$(readlink "$p") || die "cannot resolve $1"
    case "$link" in /*|?:*) p=$link ;; *) p=${p%/*}/$link ;; esac
  done
  name=${p##*/}; dir=${p%/*}
  while [ ! -d "$dir/" ]; do
    [ ! -e "$dir" ] && [ ! -L "$dir" ] && [ "${dir%/*}" != "$dir" ] || die "cannot resolve $1"
    part=${dir##*/}; dir=${dir%/*}
    case "$part" in ''|.) ;; ..) die "cannot resolve $1" ;; *) name=$part/$name ;; esac
  done
  dir=$(real "$dir") || die "cannot resolve $1"
  if [ -n "$2" ]; then
    case "$dir/" in "$2/"*) ;; *) die "$1 leads outside $2, so nothing was applied." ;; esac
  fi
  # The nearest existing folder can have several spellings, even when its child is new.
  case "$OSTYPE" in cygwin*|msys*) name=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]') ;; esac
  for ((j=1; j<=i; j++)); do
    if [ "$1" -ef "${files[j]}" ] || { [ "$dir" -ef "${dirs[j]}" ] && [ "$name" = "${names[j]}" ]; }; then
      die "$1 names the same file twice."
    fi
  done
  i=$((i + 1)); files[i]=$1; dirs[i]=$dir; names[i]=$name
}
git_store() { (cd "$1" && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P); } # shared by all worktrees of a repository
check_id() {
  case "$1" in ''|*/*|*\\*|.*) die "'$1' is not a change id" ;; esac
}
shared_as() { # shared_as <id>: a closed change as the other projects see it, without the date
  local why; why=$(awk '/^## Why/ { on = 1; next } /^## / { on = 0 } on && NF { print; exit }' "$D/closed/$1/change.md")
  echo "$project: [$(field "$D/closed/$1" kind)] $(field "$D/closed/$1" title). Why: $(text "$why")"
}
find_change() { # find_change <folder> <id>
  check_id "$2"
  [ -f "$D/$1/$2/change.md" ] || die "no change $2 in $1. See: dr.sh pending"
  C="$D/$1/$2"
}

case "$cmd" in
init)
  if setup_done && [ -s "$D/project-root" ]; then need_setup; echo "daily-review: already set up in $D"; exit 0; fi
  header="date,event,id,kind,title"
  if [ -d "$D" ]; then  # Empty files, folders and the history heading can be left by an interrupted setup.
    kept=$(cd "$D" && find . ! -type d ! -path ./history.csv ! -size 0c -print) && [ -z "$kept" ] &&
      [ ! -L "$D/history.csv" ] && { [ ! -s "$D/history.csv" ] || echo "$header" | cmp -s - "$D/history.csv"; } ||
      die "$D has records but no usable project-root, so restore project-root from a backup or set DAILY_REVIEW_PROJECT to another name."
  fi
  mkdir -p "$D/facts" "$D/pending" "$D/open" "$D/closed" "$D/rejected" || die "cannot create $D"
  printf '%s\n' "$root" > "$D/project-root"
  echo "$header" > "$D/history.csv"
  : > "$D/lessons.md"; : > "$D/notes.md"; : > "$D/decisions.md"; : > "$D/ideas.md"; : > "$D/stuck.md"
  echo "daily-review: set up for '$project' in $D"
  echo "Project folder: $root ($([ $isgit = 1 ] && echo "Git repository${repo#"$root"}" || echo "no Git, so facts come from changed files"))"
  ;;

status)
  if ! setup_done; then echo "daily-review: '$project' is not set up. Run: dr.sh init"; exit 0; fi
  need_setup
  last=never; [ -s "$D/last-review" ] && last=$(when "$(cat "$D/last-review")" '%Y-%m-%d %H:%M UTC')
  echo "Project: $project ($root)"; echo "Kept in: $D"; echo "Last review: $last"
  echo "Waiting for the user:"; list pending staged
  echo "Applied, not yet proven:"; list open approved
  ;;

note|lesson)
  need_setup; [ -n "${1:-}" ] || die "say what to record: dr.sh $cmd \"<text>\""
  echo "$today $(text "$1")" >> "$D/${cmd}s.md" || die "cannot write $D/${cmd}s.md"
  echo "daily-review: $cmd recorded"
  ;;

idea)
  need_setup; [ -n "${1:-}" ] || die "usage: dr.sh idea \"<text>\"  or  dr.sh idea drop <number>"
  if [ "$1" = drop ]; then
    case "${2:-}" in ''|*[!0-9]*) die "usage: dr.sh idea drop <number>" ;; esac
    [ "$2" -ge 1 ] && [ "$2" -le "$(grep -c . "$D/ideas.md" 2>/dev/null)" ] || die "there is no idea number $2"
    sed "${2}d" "$D/ideas.md" > "$D/ideas.tmp" && mv "$D/ideas.tmp" "$D/ideas.md" || die "cannot write $D/ideas.md"
    echo "daily-review: idea $2 taken off the list"
  else echo "$today $(text "$1")" >> "$D/ideas.md" || die "cannot write $D/ideas.md"; echo "daily-review: idea kept for a later day"; fi
  ;;

stuck)  # one line a job: date [reason, model] job. What failed: text
  usage='usage: dr.sh stuck "<job>" unclear|no-check|model "<what failed, and what would show it is right>" [<model that tried it>]  or  dr.sh stuck drop <number>'
  need_setup; [ -n "${1:-}" ] && [ -n "${2:-}" ] || die "$usage"
  if [ "$1" = drop ]; then
    case "$2" in *[!0-9]*) die "$usage" ;; esac
    [ "$2" -ge 1 ] && [ "$2" -le "$(grep -c . "$D/stuck.md" 2>/dev/null)" ] || die "there is no unfinished job number $2"
    sed "${2}d" "$D/stuck.md" > "$D/stuck.tmp" && mv "$D/stuck.tmp" "$D/stuck.md" || die "cannot write $D/stuck.md"
    echo "daily-review: unfinished job $2 taken off the list"
  else
    case "$2" in unclear|no-check|model) ;; *) die "$usage" ;; esac
    [ -n "${3:-}" ] || die "$usage"
    # Never guessed: the review runs later, and maybe on another model than the one that tried the job.
    case "${4:-}" in *[!A-Za-z0-9._-]*) die "name the model by its id, such as the one in the facts file" ;; esac
    echo "$today [$2, ${4:-model unknown}] $(text "$1"). What failed: $(text "$3")" >> "$D/stuck.md" || die "cannot write $D/stuck.md"
    echo "daily-review: unfinished job kept, to try again later"
  fi
  ;;

decision)
  need_setup; [ -n "${1:-}" ] && [ -n "${2:-}" ] || die "say what was decided and why: dr.sh decision \"<what>\" \"<why>\""
  echo "$today $(text "$1"). Why: $(text "$2")" >> "$D/decisions.md" || die "cannot write $D/decisions.md"
  echo "daily-review: decision recorded in $D/decisions.md"
  ;;

collect)
  need_setup
  since=$((now - 86400)); first=1
  if [ -s "$D/last-review" ]; then since=$(cat "$D/last-review"); first=0; fi
  case "$since" in ''|*[!0-9]*) since=$((now - 86400)); first=1 ;; esac
  iso=$(when "$since" '%Y-%m-%dT%H:%M:%SZ'); day=$(when "$since" '%Y-%m-%d')
  out="$D/facts/$today.md"
  {
    echo "# Facts for $project, $(when "$since" '%Y-%m-%d %H:%M') to $(when "$now" '%Y-%m-%d %H:%M') UTC"
    [ "$first" = 0 ] || echo "First review here: the period is the last 24 hours."
    echo; echo "## Applied changes not yet proven (check these first)"; list open approved
    echo; echo "## Changes waiting for the user"; list pending staged
    echo; echo "## Notes recorded during work"
    awk -v d="$day" '$1 >= d' "$D/notes.md" | sed 's/^/- /' | tail -40 | grep . || echo "- none"
    echo; echo "## Earlier lessons (a lesson seen on two days is a candidate for a skill or a rule)"
    tail -20 "$D/lessons.md" | sed 's/^/- /' | grep . || echo "- none"

    echo; echo "## Ideas kept from earlier days (a quiet day takes its change from here; number for: dr.sh idea drop)"
    awk '{ print NR ". " $0 }' "$D/ideas.md" 2>/dev/null | head -15 | grep . || echo "- none"
    if [ -s "$D/stuck.md" ]; then
      echo; echo "## Jobs AI could not finish (number for: dr.sh stuck drop)"
      m=$(newest_model); [ -z "$m" ] || echo "Newest Claude model used on this computer: $m."
      awk -v m="$m" '{ new = ""; if (m != "" && $2 == "[model," && $3 ~ /^claude-/ && $3 != m "]") new = "  THE MODEL HAS CHANGED SINCE"; print NR ". " $0 new }' "$D/stuck.md" | head -15
    fi
    echo; echo "## Proven in other projects on this computer (does one apply here too?)"
    grep -v "^[0-9-]* $project: " "$home/_shared/proven.md" 2>/dev/null | tail -15 | sed 's/^/- /' | grep . || echo "- none"

    echo; echo "## Claude Code sessions in this project"
    tools=0; toolerr=0; corrections=0
    logs="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"
    sessions_unavailable=
    if [ ! -d "$logs" ]; then sessions_unavailable="no session records at $logs"
    elif ! command -v perl > /dev/null 2>&1; then sessions_unavailable="Perl is not installed"
    fi
    if [ -n "$sessions_unavailable" ]; then echo "Not read: $sessions_unavailable."
    else
      alt=$root; command -v cygpath > /dev/null 2>&1 && alt=$(cygpath -m "$root" 2>/dev/null)
      perl "$(dirname "$0")/sessions.pl" "$logs" "$iso" "$D/sessions.new" "$root" "$alt" 2>/dev/null || echo "Not read: the session records could not be parsed."
      [ ! -f "$D/sessions.new" ] || { IFS=, read -r tools toolerr corrections < "$D/sessions.new"; rm -f "$D/sessions.new"; }
    fi

    commits=0; fixes=0; ciruns=0; cifailed=0; cicancelled=0; ciunknown=0
    if [ "$isgit" = 1 ]; then
      # Git Bash skips automatic path conversion when the path contains brackets.
      gitrepo=$repo
      command -v cygpath > /dev/null 2>&1 && gitrepo=$(cygpath -m "$repo")
      echo; echo "## Git (commit times in UTC)"
      [ "$repo" = "$root" ] || echo "Repository: ${repo#"$root"/}"
      # Every local branch is counted, not only the checked-out one: work on review branches and in worktrees
      # is the day's work too.
      here=$(git -C "$gitrepo" rev-list --count --since="$iso" HEAD 2>/dev/null || echo 0)
      n=$(git -C "$gitrepo" rev-list --count --since="$iso" --branches HEAD 2>/dev/null || echo 0); commits=$n
      behind=$(git -C "$gitrepo" rev-list --count 'HEAD..@{upstream}' 2>/dev/null || echo 0)
      [ "$behind" = 0 ] || echo "This checkout is $behind commits behind its remote branch as last fetched: files read here may be out of date. Stage a change from current files."
      echo "Commits: $n on all local branches, $here of them on the checked-out one. Uncommitted files: $(git -C "$gitrepo" status --porcelain 2>/dev/null | wc -l | tr -d ' '). Branch: $(git -C "$gitrepo" rev-parse --abbrev-ref HEAD 2>/dev/null)."
      if [ "$n" != 0 ]; then
        fixes=$(git -C "$gitrepo" log --branches HEAD --since="$iso" --pretty=%s 2>/dev/null | grep -ciE '^([^:[:space:]][^:]*:[[:space:]]*)?(revert|fix|hotfix)([^[:alnum:]_]|$)')
        echo "Commits marked as a fix or a revert in their title: $fixes."
        TZ=UTC0 git -C "$gitrepo" log --branches HEAD --since="$iso" --date=format-local:'%m-%d %H:%M' --pretty='- %h %cd %s' -40 2>/dev/null
        if [ "$n" != "$here" ]; then
          echo "Branches with commits in the period:"
          git -C "$gitrepo" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null | while IFS= read -r br; do
            k=$(git -C "$gitrepo" rev-list --count --since="$iso" "$br" 2>/dev/null || echo 0)
            [ "$k" = 0 ] || echo "- $br: $k"
          done | head -15
        fi
        echo "Files changed most often:"
        git -C "$gitrepo" log --branches HEAD --since="$iso" --name-only --pretty=format: 2>/dev/null | grep . | sort | uniq -c | sort -rn | head -10 | sed 's/^ */- /'
      fi
      url=$(git -C "$gitrepo" remote get-url origin 2>/dev/null)
      case "$url" in *github.com*)
        echo; echo "## GitHub"
        if ! command -v gh > /dev/null 2>&1; then echo "Not read: the gh tool is not installed."
        else
          prs=$(cd "$repo" && GH_PROMPT_DISABLED=1 gh pr list --state merged --limit 30 --json number,title,mergedAt --jq ".[] | select(.mergedAt >= \"$iso\") | \"- #\(.number) \(.title)\"" 2>/dev/null) || prs=FAILED
          if [ "$prs" = FAILED ]; then echo "Not read: gh could not list pull requests (not signed in, or no access)."
          else
            echo "Merged pull requests:"; printf '%s\n' "${prs:-- none}"
            rows=$(cd "$repo" && GH_PROMPT_DISABLED=1 gh run list --limit 60 --json conclusion,workflowName,headBranch,createdAt,databaseId --jq ".[] | select(.createdAt >= \"$iso\") | \"\(.createdAt)\t\(.databaseId)\t\(.conclusion) \(.workflowName) on \(.headBranch)\"" 2>/dev/null) || rows=
            # A workflow name can span lines. Only a new run starts with the timestamp and ID columns.
            rows=$(awk -F '\t' '
              NR > 1 { printf "%s", (NF >= 3 && $1 ~ /^[0-9-]+T/ && $2 ~ /^[0-9]+$/) ? "\n" : " " }
              { sub(/\r$/, ""); printf "%s", $0 }' <<< "$rows")
            runs=$(cut -f3- <<< "$rows")
            ciruns=$(grep -c . <<< "$runs"); reported=$(grep -c '^failure ' <<< "$runs")
            # Check the newest five once. Keep the descriptions until the counts are known.
            details=
            while IFS=$'\t' read -r created id run; do
              result=$(run_jobs "$id")
              case "${result%%$'\n'*}" in
                failed) cifailed=$((cifailed + 1)) ;;
                cancelled) cicancelled=$((cicancelled + 1)) ;;
              esac
              printf -v details '%s- %s (run %s)\n%s\n' "$details" "${run#failure }" "$id" "${result#*$'\n'}"
            done < <(awk -F '\t' '$3 ~ /^failure /' <<< "$rows" | sort -r | head -5)
            ciunknown=$((reported - cifailed - cicancelled))
            cicancelled=$((cicancelled + $(grep -c '^cancelled ' <<< "$runs")))  # GitHub names most cancelled runs itself
            echo "CI runs: $ciruns, confirmed failures: $cifailed, cancelled only: $cicancelled, not established: $ciunknown."
            if [ "$reported" != 0 ]; then
              echo "Runs GitHub marked as failures before checking jobs:"
              grep '^failure ' <<< "$runs" | sort | uniq -c | sed 's/^ */- /' | head -10
              printf '%s' "$details"
            fi
          fi
        fi ;;
      esac
    else
      echo; echo "## Files changed (this folder has no Git)"
      recent=(-mtime -1)
      [ "$first" = 1 ] || recent=(-newer "$D/last-review")
      files=$(cd "$root" && find . \( -name '.*' ! -name . -o -name node_modules \) -prune -o -type f "${recent[@]}" -print)
      echo "Count: $(grep -c . <<< "$files")."
      grep . <<< "$files" | head -40 | sed 's/^/- /'
    fi

    echo; echo "## Good practice in this project"
    has_in() { # exact paths first, then simple names up to two folders down
      local prefix=$1 f hit names=()
      shift
      for f in "$@"; do
        # A child repository might itself be called "test".
        if [ -e "$f" ] && [ ! -e "${f%%/*}/.git" ]; then echo "$prefix$f"; return 0; fi
        case "$f" in */*) continue ;; esac
        names+=(-o -name "$f")
      done
      hit=$(find . -maxdepth 3 \( "${skip[@]}" \) -prune -o \( "${names[@]:1}" \) -print | head -1)
      [ -z "$hit" ] || { echo "$prefix${hit#./}"; return 0; }
      [ "$1" = tests ] || return 1
      hit=$(find . \( "${skip[@]}" \) -prune -o -type f ! -name '.env.*' \( -name '*.test.*' -o -name '*.spec.*' \
        -o -name '*_test.go' -o -name 'test_*.py' -o -name '*_test.py' \) -print | head -1)
      [ -n "$hit" ] || return 1
      echo "$prefix${hit#./}"
    }
    has() { # called in a command substitution, so cd stays local to this search
      cd "$root" || return 1
      has_in "" "$@" && return 0
      [ "$repo" != "$root" ] && cd "$repo" || return 1
      skip=(-name .git -o -name node_modules)
      has_in "${repo#"$root"/}/" "$@"
    }
    stale() { # how far a document lags behind the work, where Git can tell
      [ "$isgit" = 1 ] || return 0
      doc=${1#./}
      [ "$repo" = "$root" ] || case "$doc" in "${repo#"$root"/}"/*) doc=${doc#"${repo#"$root"/}"/} ;; *) echo " (outside the repository)"; return 0 ;; esac
      c=$(git -C "$gitrepo" log -1 --format=%H -- "$doc" 2>/dev/null); [ -n "$c" ] || { echo " (not committed)"; return 0; }
      echo " (last changed $(( (now - $(git -C "$gitrepo" log -1 --format=%ct "$c")) / 86400 )) days ago, $(git -C "$gitrepo" rev-list --count "$c..HEAD" 2>/dev/null) commits since)"
    }
    missing=0
    f=$(has README.md README README.txt readme.md) && echo "- What the project is: $f$(stale "$f")" || { echo "- What the project is: MISSING (no README)"; missing=$((missing + 1)); }
    f=$(has AGENTS.md CLAUDE.md .claude/CLAUDE.md) && echo "- Instructions for AI sessions: $f$(stale "$f")" || { echo "- Instructions for AI sessions: MISSING (no AGENTS.md or CLAUDE.md)"; missing=$((missing + 1)); }
    f=$(has CHANGELOG.md CHANGES.md HISTORY.md) && echo "- Change notes: $f$(stale "$f")" || echo "- Change notes: none"
    f=$(has tests test spec __tests__) && echo "- Tests: $f" || echo "- Tests: no tests folder found"
    f=$(has .github/workflows .gitlab-ci.yml .circleci) && echo "- Automatic checks: $f" || echo "- Automatic checks: none found"
    [ "$isgit" = 1 ] || echo "- History: NO GIT, so nothing here can be undone or compared"
    echo "- Decisions recorded: $(grep -c . "$D/decisions.md" 2>/dev/null) in all, in this period:"
    awk -v d="$day" '$1 >= d' "$D/decisions.md" 2>/dev/null | sed 's/^/  - /' | tail -20 | grep . || echo "  - none"

    cx=${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}
    if ls "$cx"/runs-log*.csv > /dev/null 2>&1; then
      echo; echo "## Codex hand-off runs (all projects on this computer share this record)"
      cat "$cx"/runs-log*.csv 2>/dev/null | tr -d '\r' | awk -F, -v s="${iso%:*}" '
        $1 >= s && $1 ~ /^[0-9]/ { n++; min += $7; if ($8 != 0) bad++; t[$2]++; if ($3 ~ /-[0-9]+[a-z]?$/) { r = $3; sub(/.*-/, "", r); if (r + 0 > top[$2] + 0) top[$2] = r + 0 } }
        END { printf "Runs: %d. Minutes: %d. Ended with an error: %d.\n", n, min, bad; for (k in t) printf "- %s: %d runs%s\n", k, t[k], (top[k] >= 4 ? ", reached round " top[k] : "") }' | head -30
    fi

    echo; echo "## Environment"
    unavailable=; nolist=
    read_plugins || nolist=yes
    if ! { [ -z "$nolist" ] && rows=$(plugin_versions) && versions=$(sort <<< "$rows"); }; then
      echo "Claude plugin list unavailable. Plugin changes were not checked."
      unavailable=yes
      versions=$(grep '^plugin ' "$D/environment.txt" 2>/dev/null)
    fi
    env_now=$(
      echo "system: $(uname -s) $(uname -r | cut -d- -f1)"
      for tool in git gh claude codex node python3; do
        command -v "$tool" > /dev/null 2>&1 || continue
        echo "$tool: $("$tool" --version 2>/dev/null | head -1 | tr -d '\r')"
      done
      [ -z "$versions" ] || printf '%s\n' "$versions"
    )
    if [ -f "$D/environment.txt" ]; then
      # Older records may repeat a version installed in two scopes.
      changed=$(diff <(awk -v keep="$unavailable" 'keep || !/^plugin / || !seen[$0]++' "$D/environment.txt") \
                     <(printf '%s\n' "$env_now") | grep '^[<>]' | sed 's/^</- before:/; s/^>/- now:/')
      if [ -n "$changed" ]; then echo "Changed since the last review:"; printf '%s\n' "$changed"
      elif [ "$unavailable" ]; then echo "No change in tools since the last review."
      else echo "No change in tools or plugin versions since the last review."; fi
    else
      echo "First record of the tools and plugin versions:"; printf '%s\n' "$env_now" | grep -v '^plugin ' | sed 's/^/- /'
      [ "$unavailable" ] || echo "- Claude Code plugins recorded: $(grep -c '^plugin ' <<< "$env_now")"
    fi
    printf '%s\n' "$env_now" > "$D/environment.new"

    # Unused tools are looked at once for all projects: every 30 days, or a week after the last time when a plugin was added.
    last=$(cat "$home/_shared/tools-last" 2>/dev/null); case "$last" in ''|*[!0-9]*) last=0 ;; esac
    days=$(( (now - last) / 86400 )); due=; blocked=
    if [ "$days" -ge 30 ]; then due="it was last made $days days ago"; [ "$last" != 0 ] || due="it was never made"
    elif [ "$days" -ge 7 ] && command -v claude > /dev/null 2>&1; then
      if ! command -v perl > /dev/null 2>&1; then
        blocked="Perl is needed to check for new plugins"
      else
        added=$(tool_plugins | awk -F'\t' '$3 == "on" { print $1 }' | sort -u | grep -vxF -f <(cat "$home/_shared/tools-plugins" 2>/dev/null; echo " ") | tr '\n' ' ')
        [ -z "$added" ] || due="new since the last one: ${added% }"
      fi
    fi
    if [ -n "$due" ]; then
      blocked=$sessions_unavailable
      # Without the claude command the report still works, only without the list.
      [ -n "$blocked" ] || [ -z "$nolist" ] || ! command -v claude > /dev/null 2>&1 || blocked="the Claude plugin list is unavailable"
    fi
    if [ -n "$due" ] || [ -n "$blocked" ]; then
      echo; echo "## Unused tools"
      if [ -n "$blocked" ]; then echo "Cannot make the report on unused tools: $blocked."
      else echo "The report on unused tools is due ($due). Run: dr.sh tools"; fi
    fi
    echo "$today,$commits,$fixes,$ciruns,$cifailed,$tools,$toolerr,$corrections,$missing,$cicancelled,$ciunknown" > "$D/metrics.new"
  } > "$out" 2>/dev/null || die "cannot write $out"
  cat "$out"; echo; echo "Saved: $out"
  ;;

propose)
  need_setup
  kind=${1:-}; title=${2:-}; [ $# -ge 2 ] || die "usage: dr.sh propose <kind> \"<title>\" [file...]"
  shift 2
  case "$kind" in check|default|skill|rule|other) ;; *) die "kind must be one of: check, default, skill, rule, other" ;; esac
  [ -n "$title" ] || die "the change needs a title"
  if [ -z "${DAILY_REVIEW_MORE:-}" ]; then
    for c in "$D"/pending/"${today//-/}"-*/ "$D"/open/"${today//-/}"-*/ "$D"/rejected/"${today//-/}"-*/; do
      [ -d "$c" ] && die "today already has a change ($(basename "$c")). One change a day. If the user asked for another, set DAILY_REVIEW_MORE=1."
    done
  fi
  i=0; own=$(real "$home") || die "cannot resolve $home"
  for f in "$@"; do  # every target is checked before anything is created
    case "$f" in /*|?:*) abs=$f ;; *) abs="$root/$f" ;; esac
    case "$abs" in "$home"/*) die "$f is inside daily-review's own folder" ;; esac
    [ ! -d "$abs" ] || die "$f is a folder. Name the files."
    case "$abs" in *$'\t'*|*$'\r'*|*$'\n'*) die "a target cannot contain a tab or line break" ;; esac
    add_target "$abs" ""
    case "${dirs[i]}/" in "$own/"*) die "$f is inside daily-review's own folder" ;; esac
  done
  n=1; while ls -d "$D"/*/"${today//-/}-$n" > /dev/null 2>&1; do n=$((n + 1)); done
  id="${today//-/}-$n"; C="$D/pending/$id"; mkdir -p "$C/base" "$C/new" || die "cannot create $C"
  printf 'title: %s\nkind: %s\nstaged: %s\n\n## Why\n\n(the lesson behind it, as a rule plus one clause of why)\n\n## What changes\n\n(in plain words)\n\n## How we will know it is in effect\n\n(the fact a later review can check)\n' "$(text "$title")" "$kind" "$today" > "$C/change.md"
  : > "$C/targets"
  for ((k=1; k<=i; k++)); do
    abs=${files[k]}; printf '%s\t%s\n' "$k" "$abs" >> "$C/targets"
    if [ -f "$abs" ]; then cp "$abs" "$C/base/$k" && cp "$abs" "$C/new/$k" || die "cannot copy $abs"; else : > "$C/new/$k"; fi
  done
  event staged "$id" "$kind" "$title"
  echo "daily-review: staged $id in $C"
  echo "Fill in change.md."
  [ "$i" = 0 ] || { echo "Edit these copies, not the real files:"; while IFS=$'\t' read -r k abs; do echo "  $C/new/$k  ->  $abs"; done < "$C/targets"; }
  [ "$i" != 0 ] || echo "No file is named, so approving it only marks it approved: the change itself is then done by hand."
  ;;

pending)
  need_setup; echo "Waiting for the user:"; list pending staged
  ;;

diff)
  need_setup; id=${1:-}
  if [ -f "$D/pending/$id/change.md" ]; then find_change pending "$id"; else find_change open "$id"; fi
  cat "$C/change.md"; echo
  while IFS=$'\t' read -r k abs; do
    [ -n "$k" ] || continue
    if [ -f "$C/base/$k" ]; then diff -u --label "$abs (now)" --label "$abs (proposed)" "$C/base/$k" "$C/new/$k" || true
    else echo "New file: $abs"; sed 's/^/+ /' "$C/new/$k"; fi
  done < "$C/targets"
  ;;

approve)
  need_setup; find_change pending "${1:-}"; id=$1
  grep -q '^(the lesson behind it' "$C/change.md" && die "change.md of $id still has its placeholder text. Fill it in first."
  # --in <folder>: the project's files are written into another checkout of it (a Git worktree on its own
  # branch), for a project whose rules keep the main checkout untouched. Files outside the project go where staged.
  check_list
  into=
  if [ "${2:-}" = --in ]; then
    [ -d "${3:-}" ] || die "usage: dr.sh approve $id --in <folder>: the folder must exist"
    into=$(real "$3") || die "cannot resolve $3"
    [ ! "$into" -ef "$root" ] || die "--in names the project folder itself. Leave it out, or name another checkout."
    store=$(git_store "$root"); other=$(git_store "$into"); top=$(git -C "$into" rev-parse --show-toplevel 2>/dev/null)
    [ -n "$store" ] && [ -n "$other" ] && [ "$store" -ef "$other" ] && [ "$top" -ef "$into" ] || die "$3 is not the top folder of a Git worktree of this project, so nothing was applied."
  elif [ -n "${2:-}" ]; then die "usage: dr.sh approve <id> [--in <folder>]"; fi
  # Nothing is written unless every file can be: a file that changed since it was staged stops the whole change.
  i=0
  while IFS=$'\t' read -r k abs; do
    [ -n "$k" ] || continue  # an empty list for a change made by hand
    rel=
    if [ -n "$into" ]; then
      rel=$(in_project "$abs")
      case "/$rel/" in */../*) die "$abs is written with .. in it, so its place in $3 is not certain. Reject $id and stage it again with a plain path." ;; esac
      [ -z "$rel" ] || abs="$into/$rel"
    fi
    add_target "$abs" "${rel:+$into}"
    if [ -f "$C/base/$k" ]; then
      [ -f "$abs" ] && cmp -s "$abs" "$C/base/$k" || die "$abs changed since $id was staged, so nothing was applied. Reject it and stage it again from the current file."
    else [ ! -e "$abs" ] || die "$abs did not exist when $id was staged and exists now, so nothing was applied."; fi
    [ -s "$C/new/$k" ] || die "the staged copy for $abs is empty. Write it in $C/new/$k first."
    ! cmp -s "$C/new/$k" "$C/base/$k" 2>/dev/null || die "the staged copy for $abs is the same as the file now. Edit $C/new/$k first."
  done <<< "$targets"
  if [ -n "$into" ]; then
    rm -f "$C/targets.in" || die "cannot replace targets.in for $id"
    for ((k=1; k<=i; k++)); do
      printf '%s\t%s\n' "$k" "${files[k]}" || die "cannot save targets for $id"
    done > "$C/targets.in" || die "cannot save targets for $id"
  fi
  for ((k=1; k<=i; k++)); do
    abs=${files[k]}
    # Only an explicit record of absence lets undo remove a file. A backup may go missing.
    [ -f "$C/base/$k" ] || : > "$C/base/$k.absent" || die "cannot record that $abs is new"
    mkdir -p "$(dirname "$abs")" && cp "$C/new/$k" "$abs" || die "could not write $abs. Files before it in $id were written: check them."
    echo "written: $abs"
  done
  [ -z "$into" ] || mv "$C/targets.in" "$C/targets" || die "the files of $id are written, but its record is not: cannot rewrite $C/targets"
  printf '\napproved: %s\n' "$today" >> "$C/change.md"
  mv "$C" "$D/open/$id" || die "cannot move $id to open"
  event approved "$id" "$(field "$D/open/$id" kind)" "$(field "$D/open/$id" title)"
  echo "daily-review: $id applied. Nothing was committed. It stays open until a review proves it is in effect: dr.sh close $id done \"<evidence>\""
  ;;

reject)
  need_setup; find_change pending "${1:-}"; id=$1
  printf '\nrejected: %s %s\n' "$today" "$(flat "${2:-}")" >> "$C/change.md"
  mv "$C" "$D/rejected/$id" || die "cannot move $id"
  event rejected "$id" "$(field "$D/rejected/$id" kind)" "$(field "$D/rejected/$id" title)"
  echo "daily-review: $id rejected. Nothing was changed."
  ;;

close)
  need_setup; find_change open "${1:-}"; id=$1; how=${2:-}
  case "$how" in done|dropped) ;; *) die "usage: dr.sh close <id> done|dropped \"<evidence>\"" ;; esac
  [ -n "${3:-}" ] || die "say what shows it: dr.sh close $id $how \"<evidence>\""
  printf '\n%s: %s %s\n' "$how" "$today" "$(flat "$3")" >> "$C/change.md"
  mv "$C" "$D/closed/$id" || die "cannot move $id"
  event "$how" "$id" "$(field "$D/closed/$id" kind)" "$(field "$D/closed/$id" title)"
  if [ "$how" = done ]; then  # a proven change is offered to the other projects on this computer
    mkdir -p "$home/_shared" && echo "$today $(shared_as "$id")" >> "$home/_shared/proven.md"
  fi
  echo "daily-review: $id closed as $how."
  ;;

undo)
  need_setup; id=${1:-}; check_id "$id"
  C="$D/open/$id"
  [ -d "$C" ] || C="$D/closed/$id"
  [ -d "$C" ] || die "$id was never applied in this project."
  [ -f "$C/change.md" ] && [ -r "$C/change.md" ] || die "missing change.md for $id, so nothing was taken back."
  # Approval is appended after the proposal, which can itself contain an example of "undone:".
  case $(awk -F: '/^(approved|undone): ./ { state=$1 } END { print state }' "$C/change.md") in
    approved) ;;
    undone) die "$id was already undone." ;;
    *) die "$id was never applied in this project." ;;
  esac
  [ -n "${2:-}" ] || die "say why: dr.sh undo $id \"<why>\""
  byhand=  # a change proposed without files has an empty list and no copies; an empty list beside copies is damaged
  [ ! -f "$C/targets" ] || [ -s "$C/targets" ] || [ -n "$(ls -A "$C/new" 2>/dev/null)" ] || byhand=" It named no files: take back by hand what was done for it."
  [ -n "$byhand" ] || { [ -f "$C/targets" ] && [ -s "$C/targets" ] && [ -r "$C/targets" ]; } || die "no saved copy for $id, so nothing was taken back."
  while IFS=$'\t' read -r k abs || [ -n "$k" ]; do  # check even a last target without a newline
    [ -n "$k" ] || continue
    [ -f "$C/new/$k" ] && [ -s "$C/new/$k" ] && [ -r "$C/new/$k" ] || die "no saved copy of the applied file $abs, so nothing was taken back."
    hint=
    if [ ! -f "$C/base/$k.absent" ]; then
      [ -f "$C/base/$k" ] && [ -r "$C/base/$k" ] || die "no saved copy of the original $abs, so nothing was taken back."
      hint=" The earlier version is $C/base/$k"
    fi
    [ -f "$abs" ] && cmp -s "$abs" "$C/new/$k" || die "$abs changed after $id was applied, so nothing was taken back.$hint"
  done < "$C/targets"
  while IFS=$'\t' read -r k abs || [ -n "$k" ]; do
    [ -n "$k" ] || continue
    if [ -f "$C/base/$k.absent" ]; then rm -f "$abs" || die "could not remove $abs"; echo "removed: $abs"
    else cp "$C/base/$k" "$abs" || die "could not restore $abs"; echo "restored: $abs"; fi
  done < "$C/targets"
  printf '\nundone: %s %s\n' "$today" "$(flat "$2")" >> "$C/change.md"
  [ "$C" = "$D/closed/$id" ] || mv "$C" "$D/closed/$id" || die "cannot move $id"
  event undone "$id" "$(field "$D/closed/$id" kind)" "$(field "$D/closed/$id" title)"
  # What was taken back here is no longer offered to the other projects.
  shared="$home/_shared/proven.md"
  if [ -f "$shared" ]; then
    LINE=$(shared_as "$id") awk 'substr($0, 12) != ENVIRON["LINE"]' "$shared" > "$shared.new" && mv "$shared.new" "$shared" || echo "daily-review: could not take $id out of $shared" >&2
  fi
  echo "daily-review: $id taken back. Nothing was committed.$byhand"
  ;;

record)
  need_setup
  case "${1:-}" in ''|*[!0-9]*) die "usage: dr.sh record <lessons kept> <id|none>" ;; esac
  [ -n "${2:-}" ] || die "usage: dr.sh record <lessons kept> <id|none>"
  event review "$2" "$1" "lessons kept"
  echo "$now" > "$D/last-review"
  [ ! -f "$D/environment.new" ] || mv "$D/environment.new" "$D/environment.txt"
  [ ! -f "$D/metrics.new" ] || { cat "$D/metrics.new" >> "$D/metrics.csv" && rm -f "$D/metrics.new"; }
  echo "daily-review: review of $today recorded."
  ;;

weekly)
  need_setup
  from=$(when $((now - 7 * 86400)) '%Y-%m-%d')
  echo "# The last seven days for $project (since $from)"
  tr -d '\r' < "$D/history.csv" | awk -F, -v d="$from" 'NR > 1 && substr($1, 1, 10) >= d { n[$2]++; if ($2 == "review") { l += $4; if ($3 == "none") q++ } }
    END { printf "Reviews: %d (%d with no change proposed). Lessons kept: %d.\nChanges staged: %d. Approved: %d. Rejected: %d. Proven and closed: %d. Dropped: %d.\n", n["review"], q, l, n["staged"], n["approved"], n["rejected"], n["done"], n["dropped"]; if (n["undone"]) printf "Taken back: %d.\n", n["undone"] }'
  before=$(when $((now - 14 * 86400)) '%Y-%m-%d')
  echo; echo "Is it getting better? These seven days against the seven before (lower is better):"
  if [ -s "$D/metrics.csv" ]; then
    tr -d '\r' < "$D/metrics.csv" | awk -F, -v a="$from" -v b="$before" '
      $1 >= a { w = 1 } $1 < a && $1 >= b { w = 2 } $1 < b { next }
      {
        days[w]++; c[w] += $2; f[w] += $3; r[w] += $4; t[w] += $6; e[w] += $7; u[w] += $8; m[w] = $9
        # Before the two extra columns, field 5 counted unverified GitHub labels.
        if (NF < 11) older[w] += $5
        else { failed[w] += $5; cancelled[w] += $10; unknown[w] += $11 }
      }
      function rate(p, q) { return q ? sprintf("%d%%", 100 * p / q) : "n/a" }
      function was(v) { return days[2] ? " (before: " v ")" : " (no earlier week yet)" }
      function ci(w,   pct, note) {
        if (older[w]) note = sprintf(" (%d from older records)", older[w])
        else if (r[w]) pct = " (" rate(failed[w], r[w]) ")"
        return sprintf("%d, confirmed failures: %d%s, cancelled only: %d, not established: %d%s",
                       r[w], failed[w], pct, cancelled[w], unknown[w] + older[w], note)
      }
      END {
        printf "- Commits marked as a fix or a revert in their title: %s%s\n", rate(f[1], c[1]), was(rate(f[2], c[2]))
        printf "- CI runs: %s%s\n", ci(1), was(ci(2))
        printf "- Failed tool calls in sessions: %s%s\n", rate(e[1], t[1]), was(rate(e[2], t[2]))
        printf "- Times the user stopped or corrected Claude: %d%s\n", u[1], was(u[2] + 0)
        printf "- Basic documents missing: %d%s\n", m[1], was(m[2] + 0)
      }'
  else echo "- no numbers yet"; fi
  echo; echo "Waiting for the user:"; list pending staged
  echo; echo "Applied, not yet proven:"; list open approved
  echo; echo "Decisions of these days:"; awk -v d="$from" '$1 >= d' "$D/decisions.md" 2>/dev/null | sed 's/^/- /' | grep . || echo "- none"
  echo; echo "Lessons of these days:"; awk -v d="$from" '$1 >= d' "$D/lessons.md" | sed 's/^/- /' | grep . || echo "- none"
  ;;

tools)  # for the whole computer, so it needs no project that is set up. It only reports.
  logs="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  [ -d "$logs/projects" ] || die "no session records at $logs/projects"
  command -v perl > /dev/null 2>&1 || die "Perl is needed to read the session records"
  # Legacy text can confirm a successful list but does not guarantee paths or enabled states.
  # With no claude command (only the desktop app) there is no list to read: the report is made without it.
  if ! command -v claude > /dev/null 2>&1; then installed=; legacy=yes
  else
    read_plugins && { [ -z "$legacy" ] || plugin_versions >/dev/null; } ||
      die "Claude plugin list unavailable. The previous tools report was kept."
  fi
  S="$home/_shared"; mkdir -p "$S" && tool_plugins > "$S/tools-installed.new" || die "cannot write $S"
  for p in "$home"/*/project-root; do [ -f "$p" ] || continue; p=${p%/project-root}; printf '%s\t%s\n' "$(basename "$p")" "$(cat "$p/project-root")"; done > "$S/tools-projects.new"
  out="$S/tools-$today.md"
  case "$(uname -s)" in  # where an administrator's settings lie: they can block a connector
    Darwin) managed="/Library/Application Support/ClaudeCode" ;;
    MINGW*|MSYS*|CYGWIN*) managed="$(cygpath -u "${PROGRAMFILES:-C:/Program Files}")/ClaudeCode" ;;
    *) managed=/etc/claude-code ;;
  esac
  { echo "# Tools on this computer that no chat used, $today"; echo
    perl "$(dirname "$0")/tools.pl" "$logs/projects" "$logs" "$S/tools-installed.new" "$S/tools-projects.new" "$S/connector-names.txt" "$managed"; } > "$out.new" || die "the session records could not be read"
  mv "$out.new" "$out"
  if [ -z "$legacy" ]; then
    awk -F'\t' '$3 == "on" { print $1 }' "$S/tools-installed.new" | sort -u > "$S/tools-plugins"
  fi
  echo "$now" > "$S/tools-last"
  rm -f "$S/tools-installed.new" "$S/tools-projects.new"
  cat "$out"; echo; echo "Saved: $out. Nothing was switched off."
  ;;

*) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; [ -z "$cmd" ] || [ "$cmd" = help ] || exit 2 ;;
esac
