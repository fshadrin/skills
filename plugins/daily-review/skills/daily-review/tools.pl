#!/usr/bin/env perl
# Counts from Claude Code's own session records which connectors, plugins and skills were offered to Claude and which
# were used, and lists what falls under the rule for unused tools. Reads only; it never switches anything off.
# Prints names, counts, dates and project names, never chat text. Run by dr.sh tools:
#   perl tools.pl <projects folder> <Claude's settings folder> <installed plugins, one a line: name TAB folder TAB on or off>
#                 <projects, one a line: name TAB folder> <connector names, one a line: id and name>
#                 <folder of the administrator's settings>
# The rule is the one of Microsoft's TokenEconomizer: never used, although it was offered in 5 chats, or in 2 chats
# with 10 messages between them.
use strict; use warnings;
eval { require JSON::PP; 1 } or do { print "Not read: this Perl has no JSON::PP module.\n"; exit 0 };
my ($dir, $config, $plugins, $projects, $names, $managed) = @ARGV;
sub norm { my $p = lc shift; $p =~ s{\\}{/}g; $p =~ s{^([a-z]):/}{/$1/}; $p =~ s{/+$}{}; $p }
sub rows { my $f = shift; open my $h, '<', $f or return; my @r = <$h>; s/[\r\n]+$// for @r; grep { /\S/ } @r }
sub plain { my $s = shift; $s =~ s/[^A-Za-z0-9_-]/_/g; $s }
sub num { my $n = reverse shift; $n =~ s/(\d{3})(?=\d)/$1,/g; scalar reverse $n }
sub count { my ($n, $w) = @_; num($n) . " $w" . ($n == 1 ? '' : 's') }

my (%folder, %known, %root, %called);
my (%on, %off);   # one plugin can be installed twice, from two catalogs: one of them switched on is enough
my (%listed, %latest);
for (rows($plugins)) { my ($n, $p, $s) = split /\t/; $known{$n} = $listed{$n} = 1; if ($s eq 'on') { $on{$n} = 1; $folder{$n} = $p } else { $folder{$n} //= $p } }
sub short { my $s = shift; $s =~ s/^claude[._ ]ai[_ ]// ? $s =~ tr/_/ /r : $s }   # claude.ai Mail and claude_ai_Mail: Mail
for my $f ("$config/settings.json", "$managed/managed-settings.json", glob(qq("$managed/managed-settings.d/*.json"))) {
  my $s = eval { JSON::PP->new->utf8->decode(join "\n", rows($f)) }; my $d = ref $s eq 'HASH' ? $s->{deniedMcpServers} : undef;
  for (ref $d eq 'ARRAY' ? @$d : ()) { $off{'connector ' . lc plain(short($_->{serverName}))} = 1 if ref $_ eq 'HASH' && defined $_->{serverName} }
}
# Parts of the Claude app itself: they are offered like connectors, and there is nothing to switch off.
my $app = qr/^(?:connector (?:ccd_\w+|mcp-registry|visualize|terminal|Claude_Browser|claude-in-chrome|computer-use|scheduled-tasks|hearthbot|claude-code-remote|claude-artifacts|remote-devices)|plugin anthropic-skills)$/;
sub isoff {
  my $i = shift;
  return 0 if $i =~ $app;
  return $off{'connector ' . lc plain($1)} if $i =~ /^connector (.+)/;
  return 0 unless $i =~ /^plugin (.+)/;
  return !$on{$1} if $listed{$1};
  # A plugin that comes with the app is in no list. Keep the newest-chat check for unlisted plugins.
  return %on && !$latest{$i};
}
for (rows($projects)) { my ($n, $p) = split /\t/; $root{$n} = $p }
for (rows($names)) { $called{$1} = $2 if /^\W*([0-9a-f]{8})[0-9a-f-]*"?[\s:=]+"?([^"]*[^"\s,])/ }
my %byfolder = map { norm($folder{$_}) => $_ } keys %folder;

# One chat is one file at the second level. What its helpers did is in files below the folder of the same name.
my @files;
sub walk { my ($d, $depth) = @_; opendir my $h, $d or return;
  for my $e (sort grep { !/^\.\.?$/ } readdir $h) { my $p = "$d/$e"; if (-d $p) { walk($p, $depth + 1) } elsif ($e =~ /\.jsonl$/ && $depth) { push @files, $p } } }
walk($dir, 0);

my $listing = qr/"attachment":\{"type":"(deferred_tools_delta|mcp_instructions_delta|agent_listing_delta|skill_listing|prompt_snapshot)"/;
my (%chat, %seen, %newest, $from, $to);
# A copied or resumed chat repeats the lines of the first one, with their ids.
sub again { $_[0] =~ /"uuid":"([^"]+)"/ && $seen{"line $1"}++ }
sub place { # the project of a chat, by the folder it began in
  my $w = norm($_[0]{cwd}); my ($p) = sort { length $root{$b} <=> length $root{$a} } grep { my $r = norm($root{$_}); $w eq $r || index($w, "$r/") == 0 } keys %root;
  $p // $w;   # a folder that is not set up is a project of its own
}
for my $f (@files) {
  my $rel = substr($f, length($dir) + 1); my @p = split m{/}, $rel; my $helper = @p > 2; $p[1] =~ s/\.jsonl$//;
  my $c = $chat{"$p[0]/$p[1]"} ||= { messages => 0, offered => {}, used => [], opened => {}, lists => [], cwd => '', at => '' };
  open my $h, '<', $f or next; my ($snapshot, $began) = (0, 0);
  # Records can be gigabytes, so a line is looked at with cheap patterns only. A quoted name inside a text or a file that
  # was read has a backslash before its quotes and does not match them.
  while (my $l = <$h>) {
    if (!$helper) { if ($c->{cwd} eq '' && $l =~ /"cwd":"((?:[^"\\]|\\.)*)"/) { my $w = $1; $w =~ s/\\(.)/$1/g; $c->{cwd} = $w; $c->{main} = 1 } }
    if ($l =~ /"type":"assistant"/) {
      my $day = $l =~ /"timestamp":"(\d{4}-\d\d-\d\d)/ ? $1 : '';
      if (!$helper && !$began && $l =~ /"input_tokens":(\d+)/) { my $n = $1; $began = 1; for my $k (qw(cache_creation_input_tokens cache_read_input_tokens)) { $n += $1 if $l =~ /"$k":(\d+)/ } $c->{size} = $n if $n }
      my @u;
      while ($l =~ /"type":"tool_use"(?:,"id":"([^"]*)")?[^{}]*?"name":"([^"]+)"(?:,"input":(\{(?:[^{}"]|"(?:[^"\\]|\\.)*+")*+))?/g) {
        my ($id, $n, $in) = ($1 // '', $2, $3 // ''); next if $id ne '' && $seen{$id}++;   # a copied or resumed chat repeats old calls
        if ($n =~ /^mcp__/) { push @u, [tool => $n] }
        elsif ($n eq 'Skill') { push @u, [name => $1] if $in =~ /"skill":"([^"]+)"/ }
        elsif ($n eq 'Agent' || $n eq 'Task') { push @u, [name => $1] if $in =~ /"subagent_type":"([^"]+:[^"]+)"/ }
        elsif ($n eq 'Workflow') { push @u, [name => $1] if $in =~ /"name":"([^"]+:[^"]+)"/ }
        if ($in =~ m{plugins(?:\\\\|/)+(cache|synced)((?:(?:\\\\|/)+[^/\\"]+){2})}) {   # its files, run or read by hand
          my ($kind, $rest) = ($1, $2); $rest =~ s{\\+}{/}g; my @d = grep { length } split m{/+}, $rest;
          my $who = $kind eq 'cache' ? $d[1] : (grep { index($_, "/synced/" . lc "$d[0]/$d[1]") >= 0 } keys %byfolder)[0];
          $c->{opened}{$kind eq 'cache' ? $who : $byfolder{$who}} = 1 if defined $who;
        }
      }
      push @{$c->{used}}, map { [@$_, $day] } @u;
      next;
    }
    next if $helper;
    if ($l =~ /"type":"user"/) {
      next if $l =~ /"tool_use_id"|"isSidechain":true/;
      if ($l =~ m{"content":"[^"]{0,300}<command-name>/?([^<"\\]+)</command-name>}) {
        my $n = $1; my $day = $l =~ /"timestamp":"(\d{4}-\d\d-\d\d)/ ? $1 : ''; my $id = $l =~ /"uuid":"([^"]+)"/ ? $1 : "$n $l";
        push @{$c->{used}}, [name => $n, $day] unless $seen{$id}++;
      }
      $c->{messages}++ unless $l =~ /"isMeta":true|"isCompactSummary":true/ || again($l);
      next;
    }
    next unless $l =~ $listing; my $kind = $1;
    $c->{own} = 1 unless again($l);
    if ($kind eq 'prompt_snapshot') { next if $snapshot || $l !~ /"tools":\[/; $snapshot = 1 }   # the tools loaded at the start
    if ($l =~ /"timestamp":"([^"]+)"/) { $c->{at} = $1 if $c->{at} eq ''; $from = $1 if !defined $from || $1 lt $from; $to = $1 if !defined $to || $1 gt $to }
    my $o = $c->{offered};
    if ($kind eq 'prompt_snapshot') { $o->{"tool\t$1"} = 1 while $l =~ /"name":"(mcp__[^"]+)"/g }
    elsif ($kind eq 'deferred_tools_delta') { if ($l =~ /"addedNames":\[([^\]]*)\]/) { my $x = $1; $o->{"tool\t$1"} = 1 while $x =~ /"(mcp__[^"]+)"/g } }
    elsif ($kind eq 'mcp_instructions_delta') { if ($l =~ /"addedNames":\[([^\]]*)\]/) { my $x = $1; $o->{"tool\tmcp__" . plain($1) . '__'} = 1 while $x =~ /"([^"]+)"/g } }
    elsif ($kind eq 'agent_listing_delta') { if ($l =~ /"addedTypes":\[([^\]]*)\]/) { my $x = $1; $o->{"agent\t$1"} = 1 while $x =~ /"([^"]+:[^"]+)"/g } }
    else {
      if ($l =~ /"names":\[([^\]]*)\]/) { my $x = $1; $o->{"skill\t$1"} = 1 while $x =~ /"([^"]+)"/g }
      elsif ($l =~ /"content":"((?:[^"\\]|\\.)*+)"/) { my $x = "\\n$1"; $o->{"skill\t$1"} = 1 while $x =~ /\\n- ([^\s\\]+?):?(?=\s|\\n|$)/g }
    }
    push @{$c->{lists}}, [$kind, $l];
  }
  # Sizes are taken from the newest chat of each project only: the others give their lists back.
  next if $helper || $c->{at} eq ''; my $n = $newest{place($c)};
  if (!$n || $c->{at} gt $n->{at}) { $n->{lists} = [] if $n; $newest{place($c)} = $c } elsif ($n != $c) { $c->{lists} = [] }
}
delete $chat{$_} for grep { !$chat{$_}{main} } keys %chat;
if (!%chat) { print "No chat in the records at $dir.\n"; exit 0 }

# A name as it stands in the records, to what a person can switch off: a plugin, a connector, or a skill of the user's own.
my (%bare, %own);
for my $c (values %chat) { for (keys %{$c->{offered}}) { my ($k, $n) = split /\t/; next if $k eq 'tool'; if ($n =~ /^([^:]+):(.+)/) { $known{$1} = 1; $bare{$2}{$1} = 1 } } }
# The desktop app records a connector of the account by an id, the terminal by its name. Where the name was not given,
# the same tools under both tell that they are one.
my %has; for my $c (values %chat) { for (keys %{$c->{offered}}) { $has{$1}{$2} = 1 if /^tool\tmcp__(.+?)__(.+)/ } }
for my $id (grep { /^[0-9a-f]{8}-[0-9a-f-]+$/ && !$called{substr $_, 0, 8} } sort keys %has) {
  my @same = grep { my $o = $has{$_}; my $both = grep { $o->{$_} } keys %{$has{$id}}; $both >= 2 && $both >= 0.8 * keys %{$has{$id}} && $both >= 0.8 * keys %$o } grep { /^claude_ai_/ } keys %has;
  $called{substr $id, 0, 8} = short($same[0]) if @same == 1;
}
sub own { my ($c, $n) = @_; $own{"$c->{cwd}\t$n"} //= (grep { -f "$_/skills/$n/SKILL.md" } $config, "$c->{cwd}/.claude") ? 1 : 0 }
sub item {
  my ($c, $k, $n) = @_;
  if ($k eq 'tool') {
    $n =~ /^mcp__(.+?)__/ or return undef; my $s = $1;
    if ($s =~ /^plugin_(.+)/) { my $r = $1; my ($p) = sort { length $b <=> length $a } grep { index($r, plain($_) . '_') == 0 } keys %known; return 'plugin ' . ($p // ($r =~ /^([^_]+)/)[0]) }
    $s = $called{$1} if $s =~ /^([0-9a-f]{8})-[0-9a-f-]+$/ && $called{$1};
    return 'connector ' . short($s);
  }
  return "plugin $1" if $n =~ /^([^:]+):/;
  return own($c, $n) ? "skill $n" : undef;
}
my (%project, %offered, %messages, %used, %last, %opened, %shown);
for my $c (values %chat) {
  my $p = place($c); $project{$p} = 1;
  my %o = map { $_ => 1 } grep { defined } map { item($c, split /\t/) } keys %{$c->{offered}};
  for (keys %o) { $offered{$_}{$p}++ if $c->{own}; $messages{$_}{$p} += $c->{messages}; $shown{$_} = $c->{at} if $c->{at} gt ($shown{$_} // '') }
  for (@{$c->{used}}) {
    my ($k, $n, $day) = @$_; my @i = grep { defined } item($c, $k, $n);
    @i = map { "plugin $_" } keys %{$bare{$n}} if $k eq 'name' && !@i && $bare{$n};   # /run for /plugin:run
    for (@i) { $used{$_}{$p}++; $last{$_} = $day if $day gt ($last{$_} // '') }
  }
  $opened{"plugin $_"}++ for keys %{$c->{opened}};
}

# What the newest chat of each project was offered, and the length of that text in it.
my (%now, %chars); my ($newest) = sort { $b->{at} cmp $a->{at} } values %newest;
%latest = map { $_ => 1 } grep { defined } map { item($newest, split /\t/) } keys %{$newest->{offered}} if $newest;
my $json = JSON::PP->new->utf8; my $out = JSON::PP->new->canonical;
for my $p (keys %project) {
  my $c = $newest{$p} or next; my (%len, %tool);
  $now{$_}{$p} = 1 for grep { defined } map { item($c, split /\t/) } keys %{$c->{offered}};
  my $add = sub { my ($id, $i, $n) = @_; $len{$i} += $n if defined $i && !$tool{$id}++ };   # a list repeated later in the chat counts once
  for (sort { ($b->[0] eq 'prompt_snapshot') <=> ($a->[0] eq 'prompt_snapshot') } @{$c->{lists}}) {
    my ($kind, $l) = @$_; my $a = (eval { $json->decode($l) } || next)->{attachment};
    if ($kind eq 'prompt_snapshot') { for (@{$a->{tools}}) { my $n = $_->{name} // ''; $add->("t $n", item($c, 'tool', $n), length $out->encode($_)) if $n =~ /^mcp__/ } }
    elsif ($kind eq 'deferred_tools_delta') { my ($n, $t) = @$a{qw(addedNames addedLines)}; $add->("t $n->[$_]", item($c, 'tool', $n->[$_]), 1 + length($t->[$_] // $n->[$_])) for grep { $n->[$_] =~ /^mcp__/ } 0 .. $#$n }
    elsif ($kind eq 'mcp_instructions_delta') { my ($n, $t) = @$a{qw(addedNames addedBlocks)}; $add->("m $n->[$_]", item($c, 'tool', 'mcp__' . plain($n->[$_]) . '__'), 1 + length($t->[$_] // '')) for 0 .. $#$n }
    elsif ($kind eq 'agent_listing_delta') { my ($n, $t) = @$a{qw(addedTypes addedLines)}; $add->("a $n->[$_]", item($c, 'agent', $n->[$_]), 1 + length($t->[$_] // '')) for grep { $n->[$_] =~ /:/ } 0 .. $#$n }
    else { my $i; for (split /\n(?=- )/, $a->{content} // '') { next unless /^- (\S+?):?(?:\s|$)/; my $n = $1; $add->("s $n", item($c, 'skill', $n), 1 + length) } }
  }
  for (keys %len) { $chars{$_} = $len{$_} if $len{$_} > ($chars{$_} // 0) }
}
sub size { my $n = $chars{$_[0]}; defined $n ? 'about ' . num(int($n / 4 + 0.5)) . ' tokens' : 'size not recorded' }
sub sum { my $n = 0; $n += $_ for values %{$_[0] || {}}; $n }
sub ripe { my ($chats, $msgs) = @_; $chats >= 5 || ($chats >= 2 && $msgs >= 10) }
my @now = sort { ($chars{$b} // 0) <=> ($chars{$a} // 0) || $a cmp $b } keys %now;

# "Not used" is not "not needed": say where a project's instructions name it.
my %text; for my $n (sort keys %root) { my $t = ''; for my $f ("$root{$n}/AGENTS.md", "$root{$n}/CLAUDE.md", "$root{$n}/.claude/CLAUDE.md") { $t .= join "\n", rows($f), '' } $text{$n} = $t }
$text{'all projects'} = join "\n", rows("$config/CLAUDE.md");
sub notes {
  my $i = shift; my ($k, $n) = $i =~ /^(\S+) (.+)/; my @n; (my $s = $n) =~ s/^claude_ai_//; $s = join '[ _-]', map { quotemeta } split /[ _-]/, $s;
  my $re = $k eq 'plugin' && $n !~ /-/ ? qr/\b$s(?::\w|@|`|\W+plugin)/i : qr/(?<![\w-])$s(?![\w-])/i;   # a plugin called "data" is not every "data"
  my @in = grep { $text{$_} =~ $re } sort keys %text; push @n, 'Named in the instructions of: ' . join(', ', @in) . '.' if @in;
  push @n, 'Its files were opened directly in ' . count($opened{$i}, 'chat') . '.' if $opened{$i};
  push @n, 'It also works through hooks, which leave no use to count.' if $k eq 'plugin' && $folder{$n} && -e "$folder{$n}/hooks/hooks.json";
  @n ? ' ' . join(' ', @n) : '';
}
sub show { my ($head, @l) = @_; print "\n## $head\n"; print @l ? map { "- $_\n" } @l : "- none\n" }

# A folder that is not set up goes by its last name, or by its last two where two folders share it.
my %same; $same{m{([^/]+)$} ? $1 : $_}++ for keys %project;
sub label { my $p = shift; return $p if $root{$p}; my ($s) = $p =~ m{([^/]+)$}; defined $s && $same{$s} == 1 ? $s : $p =~ m{([^/]+/[^/]+)$} ? $1 : $p }
sub names { join ', ', sort map { label($_) } @_ }
my $chats = grep { $_->{own} || !$_->{at} } values %chat; my (@never, @partly, @young, @in, @gone, @idle); my $total = 0;
for my $i (@now) {
  if (isoff($i)) { push @gone, $i . ($used{$i} ? ' (used ' . count(sum($used{$i}), 'time') . ', last on ' . ($last{$i} || 'an unknown day') . ')' : ''); next }
  if (!$used{$i}) {
    if ($i =~ $app) { push @idle, $i =~ s/^\S+ //r; next }
    my ($n, $m) = (sum($offered{$i}), sum($messages{$i}));
    if (ripe($n, $m)) { push @never, "$i: offered in " . count($n, 'chat') . ', last on ' . substr($shown{$i}, 0, 10) . ', ' . size($i) . '.' . notes($i); $total += $chars{$i} // 0 }
    else { push @young, $i }
    next;
  }
  push @in, "$i: " . count(sum($used{$i}), 'time') . ', last on ' . ($last{$i} || 'an unknown day') . ', ' . size($i) . ' (' . names(keys %{$used{$i}}) . ')';
  next if $i =~ $app; my @not = grep { !$used{$i}{$_} && ripe($offered{$i}{$_} // 0, $messages{$i}{$_}) } sort keys %{$now{$i}};
  push @partly, "$i: not used in " . join(', ', map { label($_) . " (" . count($offered{$i}{$_}, 'chat') . ')' } @not) . ', ' . size($i) . ". Used in " . names(keys %{$used{$i}}) . '.' if @not;
}
printf "Read: %s in %s%s. Only what the newest chat of a project still offers is listed.\n", count($chats, 'chat'), count(scalar(keys %project), 'project'), defined $from ? ', ' . substr($from, 0, 10) . ' to ' . substr($to, 0, 10) : '';
print "The rule: never used, although offered in at least 5 chats, or in 2 chats with 10 messages between them.\n";
print "Tokens are an estimate: the length of its text at the start of a chat, divided by four.\n";
show('Never used, in any project', @never);
print 'Together about ' . num(int($total / 4 + 0.5)) . " tokens at the start of a chat that is offered all of them.\n" if @never > 1;
show('Used, but not in every project', @partly);
show('In use', @in);
show('Too new to judge', @young ? join(', ', @young) : ());
my @dark = grep { $on{$_} && !$offered{"plugin $_"} && !$used{"plugin $_"} } sort keys %folder;
show('Parts of the Claude app that were never used: nothing to switch off', @idle ? join(', ', sort @idle) : ());
show('Already off or removed, but offered in the newest chat of a project that has had none since', @gone ? join(', ', sort @gone) : ());
show('Cannot be judged: installed, but the records show nothing of it', @dark ? join(', ', @dark) : ());
show('Size of a new chat (measured, with its first message)', map { my $c = $newest{$_}; label($_) . ': ' . ($c && $c->{size} ? num($c->{size}) . ' tokens, ' . substr($c->{at}, 0, 10) : 'not recorded') } sort keys %project);
