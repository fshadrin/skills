# The reading half of codex-guard.sh. Gets the hook's JSON on standard input and prints one word:
#   allow       the command does not start Codex
#   block       it would start Codex
#   unreadable  it mentions Codex and can't be read with confidence, which the hook refuses too
# It errs towards refusing. Only programs that just read or move text (TEXT below) may carry the word codex or the
# script's name in their arguments. For any other program, an argument that names the codex program or cx.sh counts as
# starting it, and so does a shell that takes its commands from somewhere this can't see.
use strict; use warnings; use JSON::PP;
local $/; my $in = <STDIN>; my $d = eval { JSON::PP->new->utf8->decode($in) };
my $mention = qr/codex|cx/i;
if (ref $d ne "HASH" || ref $d->{tool_input} ne "HASH") { print +(defined $in && $in =~ /codex|cx|\\u[0-9a-f]{4}/i) ? "unreadable" : "allow"; exit 0; }
my $c = $d->{tool_input}{command};
if (!defined $c || ref $c) { print JSON::PP->new->canonical->encode($d->{tool_input}) =~ $mention ? "unreadable" : "allow"; exit 0; }
if ($c !~ $mention) { print "allow"; exit 0; }
my $ps = (defined $d->{tool_name} && !ref $d->{tool_name} && $d->{tool_name} eq "PowerShell") ? 1 : 0;
my ($SQ, $DQ, $BT) = ("'", '"', "`"); my %var;
my %harmless = map { $_ => 1 } qw(login logout help mcp completion features --version -v --help -h);
my %own = map { $_ => 1 } qw(check plans limits resume);
my %keyword = map { $_ => 1 } qw(if then else elif do while until ! time);
my %declare = map { $_ => 1 } qw(export local declare readonly typeset set);
my %plainwrap = map { $_ => 1 } qw(nohup time exec builtin winpty nice setsid stdbuf timeout);
my %shell = map { $_ => 1 } qw(bash sh zsh dash ksh cmd powershell pwsh iex invoke-expression eval source .);
my %coder = map { $_ => 1 } qw(python python3 py node deno bun perl ruby php osascript);  # run code given on the command line
my %TEXT = map { $_ => 1 } qw(git gh grep egrep fgrep rg echo printf cat ls dir wc head tail sed diff cd pushd popd test [ [[
  mkdir rm rmdir cp mv touch chmod stat file which type where whereis hash basename dirname realpath readlink sort uniq cut
  tr tee less more jq true false sleep date pwd read fi done esac for case in function select return exit break continue
  get-content select-string get-childitem test-path get-command write-output write-host set-location get-item
  remove-item copy-item move-item new-item out-file set-content add-content measure-object get-date);

sub base { my $w = lc shift; $w =~ s{.*[/\\]}{}; return $w; }
sub program { my $b = base(shift); $b =~ s/\.(cmd|exe|ps1|bat|com)$//; return $b; }
sub unreadable { die "unreadable\n"; }

# Splits command text into simple commands. Each is { w => words with the quotes taken off, subs => the texts of
# $(...) and `...` that the shell would run, docs => here-documents given to it }.
sub commands {
  my @ch = split //, shift; my (@cmds, @w, @subs, @pending, @docs); my ($cur, $has, $q, $i, $linestart, $skip) = ("", 0, "", 0, 0, 0);
  my $word = sub { if ($has) { if ($skip) { $skip = 0; } else { push @w, $cur; } } $cur = ""; $has = 0; };  # $skip: the word is where a redirection goes
  my $end = sub { $word->(); push @cmds, { w => [@w], subs => [@subs] } if @w || @subs; @w = (); @subs = (); $skip = 0; };
  my $paren = sub {  # at "(" : returns the text up to the matching ")" and leaves $i on it
    my ($depth, $t, $iq) = (0, "", "");
    for (; $i < @ch; $i++) {
      my $x = $ch[$i];
      if ($iq) { $iq = "" if $x eq $iq; } elsif ($x eq $SQ || $x eq $DQ) { $iq = $x; }
      elsif ($x eq "(") { $depth++; next if $depth == 1; } elsif ($x eq ")") { $depth--; return $t if $depth == 0; }
      $t .= $x;
    }
    unreadable();
  };
  my $sub = sub {  # at "$(" or a backtick: stores the text the shell would run
    if ($ch[$i] eq $BT) { my $t = ""; $i++; for (; $i < @ch && $ch[$i] ne $BT; $i++) { $t .= $ch[$i]; } unreadable() if $i >= @ch; push @subs, $t; }
    else { $i++; push @subs, $paren->(); }
    $cur .= "\$(...)"; $has = 1;
  };
  while ($i < @ch) {
    my $x = $ch[$i]; my $n = $i + 1 < @ch ? $ch[$i + 1] : "";
    if ($q eq $SQ) { if ($x eq $SQ) { if ($ps && $n eq $SQ) { $cur .= $SQ; $i++; } else { $q = ""; } } else { $cur .= $x; } }
    elsif ($q eq $DQ) {
      if ($x eq $DQ) { $q = ""; }
      elsif (!$ps && $x eq "\\" && $n =~ /["\\\$`]/) { $cur .= $n; $i++; }
      elsif ($ps && $x eq $BT && $n ne "") { $cur .= $n; $i++; }
      elsif ($x eq "\$" && $n eq "(") { $sub->(); }
      elsif (!$ps && $x eq $BT) { $sub->(); }
      else { $cur .= $x; } }
    elsif ($ps && $x eq "@" && ($n eq $SQ || $n eq $DQ)) {  # a PowerShell here-string
      my $t = ""; $i += 2; my $stop = "\n$n\@";
      for (; $i < @ch; $i++) { $t .= $ch[$i]; last if substr($t, -3) eq $stop; }
      unreadable() if $i >= @ch; $cur .= substr($t, 0, -3); $has = 1; }
    elsif ($x eq "#" && !$has) { $i++ while $i < @ch && $ch[$i] ne "\n"; next; }
    elsif ($x eq "\$" && $n eq $SQ && !$ps) { }  # $'...' : read as a plain quoted string
    elsif ($x eq $SQ || $x eq $DQ) { $q = $x; $has = 1; }
    elsif (!$ps && $x eq "\\" && $n ne "") { if ($n ne "\n") { $cur .= $n; $has = 1; } $i++; }
    elsif ($ps && $x eq $BT && $n ne "") { if ($n ne "\n") { $cur .= $n; $has = 1; } $i++; }
    elsif ($x eq "\$" && $n eq "{") { for (; $i < @ch; $i++) { $cur .= $ch[$i]; last if $ch[$i] eq "}"; } $has = 1; }
    elsif ($x eq "\$" && $n eq "(") { $sub->(); }
    elsif (!$ps && $x eq $BT) { $sub->(); }
    elsif (!$ps && $x eq "<" && $n eq "<" && ($i + 2 >= @ch || $ch[$i + 2] ne "<")) {  # a here-document
      $word->(); $i += 2; my $strip = 0; if ($i < @ch && $ch[$i] =~ /[-~]/) { $strip = 1; $i++; }
      $i++ while $i < @ch && $ch[$i] =~ /[ \t]/;
      my ($tag, $quoted) = ("", 0);
      for (; $i < @ch && $ch[$i] !~ /[\s;&|()<>]/; $i++) { if ($ch[$i] eq $SQ || $ch[$i] eq $DQ || $ch[$i] eq "\\") { $quoted = 1; } else { $tag .= $ch[$i]; } }
      unreadable() if $tag eq ""; push @pending, [$tag, $quoted, $strip]; next; }
    elsif ($x eq "\n") {
      $end->();
      for my $p (@pending) {
        my ($tag, $quoted, $strip) = @$p; my ($body, $done) = ("", 0); $i++;
        while ($i < @ch) {
          my $line = ""; for (; $i < @ch && $ch[$i] ne "\n"; $i++) { $line .= $ch[$i]; }
          (my $bare = $line) =~ s/\r$//; $bare =~ s/^\t+// if $strip;
          if ($bare eq $tag) { $done = 1; last; }
          $body .= "$line\n"; $i++;
        }
        unreadable() unless $done;
        push @docs, { from => $linestart, to => $#cmds, body => $body, quoted => $quoted };
      }
      @pending = (); $linestart = @cmds; }
    elsif ($x =~ /[<>]/ || ($x eq "&" && $n eq ">")) {  # a redirection: the number before it and the file after it are not arguments
      if ($has && $cur =~ /^[0-9]+$/) { $cur = ""; $has = 0; } else { $word->(); }
      $i++ while $i + 1 < @ch && $ch[$i + 1] =~ /[<>|]/;
      if ($i + 1 < @ch && $ch[$i + 1] eq "&") { $i++; if ($i + 1 < @ch && $ch[$i + 1] =~ /[0-9-]/) { $i++ while $i + 1 < @ch && $ch[$i + 1] =~ /[0-9-]/; } else { $skip = 1; } }
      else { $skip = 1; } }
    elsif ($x =~ /[;&|(){}]/) { $end->(); }
    elsif ($x =~ /\s/) { $word->(); }
    else { $cur .= $x; $has = 1; }
    $i++;
  }
  unreadable() if $q ne "" || @pending; $end->();
  return (\@cmds, \@docs);
}

sub filled { my $w = shift; $w =~ s/\$\{(?:env:)?(\w+)\}|\$(?:env:)?(\w+)/ my $k = lc(defined $1 ? $1 : $2); exists $var{$k} ? $var{$k} : $& /gie; return $w; }
sub script { my $w = shift; return base($w) eq "cx.sh" || $w =~ /^\$\{?(env:)?cx\}?$/i; }
sub runs { my @a = @_; return @a && !$own{lc $a[0]}; }  # a call of the script that would start a run
sub unknown { my $w = shift; return base($w) =~ /\$/ && !script($w); }  # a program named only by a variable this can't follow

# The program a simple command runs, with the words after it; keywords, assignments and plain wrappers taken off.
sub head {
  my @w = @_;
  while (@w) {
    my $b = program($w[0]);
    if ($w[0] =~ /^(\w+)=(.*)$/s) { $var{lc $1} = $2; shift @w; next; }
    if (@w >= 3 && $w[0] =~ /^\$(?:env:)?(\w+)$/i && $w[1] eq "=") { $var{lc $1} = $w[2]; return (); }
    if ($w[0] =~ /^\$(?:env:)?(\w+)=(.+)$/is) { $var{lc $1} = $2; return (); }
    if ($declare{$b}) { for my $a (@w[1 .. $#w]) { $var{lc $1} = $2 if $a =~ /^(\w+)=(.*)$/s; } return (); }
    if ($keyword{$b}) { shift @w; next; }
    if ($b eq "command") { return () if @w > 1 && $w[1] =~ /^-[vV]$/; shift @w; next; }
    if ($b eq "env" && !grep { /^-/ } @w[1 .. $#w]) { shift @w; next; }
    if ($plainwrap{$b}) { shift @w; shift @w while @w && ($w[0] =~ /^-/ || ($b eq "timeout" && $w[0] =~ /^[0-9.]+[smhd]?$/)); next; }
    last;
  }
  return @w;
}

sub starts {
  my ($text, $depth) = @_; unreadable() if $depth > 6;
  my ($cmds, $docs) = commands($text); my @text;
  for my $c (@$cmds) {
    for my $s (@{ $c->{subs} }) { return 1 if starts($s, $depth + 1); }
    my @w = head(map { filled($_) } @{ $c->{w} });
    push @text, (!@w || $TEXT{program($w[0])}) ? 1 : 0;
    next if $text[-1];
    unreadable() if unknown($w[0]);
    my $b = program($w[0]);
    if ($shell{$b}) {  # a shell with nothing to run on its line takes its commands from a pipe or a file this can't see
      my @rest = grep { !/^[-+]/ && !/^\/[a-zA-Z]$/ } @w[1 .. $#w];
      unreadable() unless @rest;
      unreadable() if unknown($rest[0]);
      unreadable() if grep { index($_, "\$(...)") >= 0 } @w[1 .. $#w];  # it runs what another command prints
    }
    for my $i (0 .. $#w) {
      my @after = @w[$i + 1 .. $#w];
      if (program($w[$i]) eq "codex") {
        my $ok = 0; for my $a (map { lc } @after) { if ($harmless{$a}) { $ok = 1; last; } next if $a =~ /^-/; last; }
        return 1 unless $ok;
      }
      elsif (script($w[$i])) { return 1 if runs(@after); }
      elsif ($i > 0 && $w[$i] =~ /[\s;&|(]/ && $w[$i] =~ $mention) {
        return 1 if starts($w[$i], $depth + 1);
        unreadable() if $coder{$b} && $w[$i] =~ /codex|cx\.sh/i;  # code in another language that names Codex
      }
    }
  }
  for my $doc (@$docs) {
    my $plain = 1; for my $k ($doc->{from} .. $doc->{to}) { $plain = 0 unless $text[$k]; }
    next unless $doc->{body} =~ $mention;
    if (!$plain) { return 1 if starts($doc->{body}, $depth + 1); }
    elsif (!$doc->{quoted}) {  # only what the shell runs while it fills the text in
      my $b = $doc->{body};
      while ($b =~ /\$\(((?:[^()]|\((?:[^()])*\))*)\)|`([^`]*)`/g) { return 1 if starts(defined $1 ? $1 : $2, $depth + 1); }
    }
  }
  return 0;
}
my $r = eval { starts($c, 0) ? "block" : "allow" };
print defined $r ? $r : "unreadable";
