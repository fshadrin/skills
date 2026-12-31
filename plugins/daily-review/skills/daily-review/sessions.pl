#!/usr/bin/env perl
# Reads Claude Code's own session records for one project and prints what went wrong in them, as facts for the
# daily review: failed tool calls, the commands that failed more than once, interruptions, refused actions and the
# user's corrections. Reads only. Run by dr.sh collect:
#   perl sessions.pl <projects folder> <since, as 2026-01-31T08:00:00Z> <metrics file> <project folder>...
# The project folder may be given in more than one spelling (/c/work/app and C:/work/app).
use strict; use warnings;
eval { require JSON::PP; 1 } or do { print "Not read: this Perl has no JSON::PP module.\n"; exit 0 };
my ($dir, $since, $metrics, @roots) = @ARGV;
sub norm { my $p = lc shift; $p =~ s{\\}{/}g; $p =~ s{^([a-z]):/}{/$1/}; $p =~ s{/+$}{}; $p }
@roots = map { norm($_) } @roots;
sub mine { my $c = norm(shift // return 0); for my $r (@roots) { return 1 if $c eq $r || index($c, "$r/") == 0 } 0 }
sub line { my $t = shift // ''; $t =~ s/\s+/ /g; $t =~ s/^ //; length($t) > $_[0] ? substr($t, 0, $_[0]) . '...' : $t }
sub text { my $c = shift; return $c unless ref $c; join ' ', map { ref $_ eq 'HASH' ? ($_->{text} // (ref $_->{content} ? text($_->{content}) : $_->{content}) // '') : '' } @$c }

# The start of a long JSON string, taken in whole characters: a UTF-8 character, an escape or a surrogate pair is
# never cut in two, because a line with half of one does not decode and would be lost.
my $char = qr/[^"\\\x80-\xFF]|[\xC0-\xFF][\x80-\xBF]*|\\u[dD][89abAB][0-9a-fA-F]{2}\\u[dD][c-fC-F][0-9a-fA-F]{2}|\\u[0-9a-fA-F]{4}|\\[^u]/;
sub cut {
  my $s = shift;   # a copy: the caller passes $1, which the next match would change
  return $s if $s =~ /from=\\"human\\"|author=\\"user\\"/;   # carries a person's message, which may stand anywhere in it
  $s =~ /^((?:$char){0,1500})/ ? $1 : '';
}
binmode STDOUT, ":encoding(UTF-8)";
my $json = JSON::PP->new->utf8; my $cut = 0;
if ($since =~ /^(\d+)-(\d+)-(\d+)T(\d+):(\d+):(\d+)/) { require Time::Local; $cut = Time::Local::timegm($6, $5, $4, $3, $2 - 1, $1) - 86400 }
# Fixed-width UTC times sort in order without the final Z. Drop only fractional zeros so .000Z equals Z.
sub time_key {
  my $t = shift // '';
  $t =~ s/Z\z//;
  $t =~ s/\.?0+\z// if index($t, '.') >= 0;
  return $t;
}
my $start = time_key($since);
my @records;
if (opendir my $top, $dir) {
  for my $sub (grep { !/^\./ } readdir $top) {
    opendir my $d, "$dir/$sub" or next;
    push @records, map { "$dir/$sub/$_" } grep { /\.jsonl$/ } readdir $d;
  }
}
my (%sess, %call, %fails, %last, %model, @fix); my ($calls, $errors, $stops, $refused, $typed, $files) = (0) x 6;
for my $f (sort @records) {
  next if ((stat $f)[9] // 0) < $cut;   # a record last written to before the period holds nothing new
  open my $h, '<', $f or next; $files++; my $stopped = 0;
  while (my $l = <$h>) {
    next unless $l =~ /"type":"(?:user|assistant)"/;
    # Cheap test before the costly decode: most lines belong to other projects, so skip a line none of whose
    # "cwd" values is in this project.
    my $here = 0;
    while ($l =~ /"cwd":"((?:[^"\\]|\\.)*)"/g) { my $c = $1; $c =~ s/\\(.)/$1/g; if (mine($c)) { $here = 1; last } }
    next unless $here;
    # A line of this project can be large (a file that was read, a long command output) and the pure-Perl decoder
    # is slow on it. So a line all of whose times are before the period is skipped, and in the others every long
    # string that carries no person's message is cut to its start, which is all that is used here.
    my $new = 0; pos($l) = 0;   # from the start: the search above stopped at the folder, and the time may stand before it
    while ($l =~ /"timestamp":"([^"]*)"/g) { if (time_key($1) ge $start) { $new = 1; last } }
    next unless $new;
    if (length($l) > 8000) { $l =~ s/"([^"\\]*+(?:\\.[^"\\]*+)*+)"/length($1) > 4000 ? '"' . cut($1) . '"' : $&/ge }
    my $e = eval { $json->decode($l) } or next;
    next unless ref $e eq 'HASH' && mine($e->{cwd}) && time_key($e->{timestamp}) ge $start && !$e->{isSidechain};
    my $c = $e->{message}{content}; $sess{$e->{sessionId} // $f} = 1;
    if ($e->{type} eq 'assistant') {
      my $m = $e->{message}{model} // ''; $model{$m}{$e->{sessionId} // $f} = 1 if $m =~ /^claude-/;
      for my $b (grep { ref $_ eq 'HASH' && ($_->{type} // '') eq 'tool_use' } ref $c ? @$c : ()) {
        $calls++; my $in = $b->{input} // {}; my $what = $b->{name} // 'tool';
        if (defined $in->{command}) { my @w = split ' ', $in->{command}; $what .= ' `' . line(join(' ', grep { defined } @w[0, 1]), 40) . '`' }
        $call{$b->{id} // ''} = $what;
      }
      next;
    }
    my $said = '';
    for my $b (ref $c ? @$c : ()) {
      next unless ref $b eq 'HASH';
      if (($b->{type} // '') eq 'tool_result') {
        my $t = text($b->{content});
        if ($t =~ /^\s*The user doesn't want to (?:proceed with this tool use|take this action)/) { $refused++; $stopped = 1 }
        elsif ($b->{is_error}) { $errors++; my $k = $call{$b->{tool_use_id} // ''} // 'tool'; $fails{$k}++; $last{$k} = line($t, 140) }
      } elsif (($b->{type} // '') eq 'text') { $said .= $b->{text} // '' }
    }
    $said = $c unless ref $c;
    next if $e->{isMeta} || $said eq '';
    if ($said =~ /^\s*\[Request interrupted by user/) { $stops++; $stopped = 1; next }
    my @typed = ($said);
    if ($said =~ /^\s*</) {   # added by the app, not typed: but it may carry a person's message, passed on from a project thread
      @typed = ();
      push @typed, $1 while $said =~ /<message\b[^>]*\bfrom="human"[^>]*>(.*?)<\/message>/gs;
      push @typed, $1 while $said =~ /<cited\b[^>]*\bauthor="user"[^>]*>(.*?)<\/cited>/gs;
      next unless @typed;
    }
    for my $t (@typed) {
      $typed++;
      if ($stopped || $t =~ /^\s*(?:no[,. !]|nope|don't|do not|stop|wrong|that's not|that is not|not what|why did you|i (?:said|told you)|instead)/i) { push @fix, line($t, 160) }
      $stopped = 0;
    }
  }
}
my $n = keys %sess;
if (!$n) { print "No session of this project in the period ($files record files looked at).\n" }
else {
  printf "Sessions: %d. Messages typed by the user: %d. Tool calls: %d, failed: %d. Interrupted by the user: %d. Actions the user refused: %d.\n", $n, $typed, $calls, $errors, $stops, $refused;
  print "Claude models used: ", join(', ', map { "$_ (" . keys(%{$model{$_}}) . " sessions)" } sort keys %model), ".\n" if %model;
  my @rep = grep { $fails{$_} > 1 } sort { $fails{$b} <=> $fails{$a} || $a cmp $b } keys %fails;
  if (@rep) { print "Failed more than once:\n"; printf "- %s: %d times. Last error: %s\n", $_, $fails{$_}, $last{$_} for @rep[0 .. ($#rep > 5 ? 5 : $#rep)] }
  if (@fix) { print "What the user said after stopping or correcting Claude:\n"; print "- $_\n" for @fix[0 .. ($#fix > 5 ? 5 : $#fix)] }
}
if (open my $m, '>', $metrics) { print $m "$calls,$errors,", $stops + $refused + @fix, "\n" }
