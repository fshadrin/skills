#!/usr/bin/env bash
# PreToolUse hook for Bash and PowerShell calls. While Codex is stopped (codex-stopped.md exists in the codex-handoff
# folder), it refuses a command that would start Codex: the codex program with anything but a harmless subcommand, or
# cx.sh with anything but check, plans, limits and resume, also from an older copy of the script, through a variable,
# a wrapper such as nohup or timeout, or a nested shell. Exit 2 blocks the call and shows stderr to Claude.
# While Codex is not stopped it decides nothing. While it is stopped, a command that mentions codex or cx and can't be
# read is refused too. It reads command text and can't follow aliases, functions or scripts that start Codex themselves:
# cx.sh's own stop check and the skill's rules still apply.
stop="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}/codex-stopped.md"
[ -e "$stop" ] || exit 0
raw=$(cat)
grep -qiE 'codex|cx' <<< "$raw" || exit 0
why=$(sed -n 2p "$stop" 2> /dev/null | tr -d '\r')
refuse() { echo "codex-handoff: Codex is stopped${why:+ ($why)}. $1 Start no Codex run, not even a retry. Save progress and report to the user, who decides. After their OK: cx.sh resume." >&2; exit 2; }
command -v perl > /dev/null 2>&1 || refuse "This command mentions Codex and could not be checked, because perl is missing, so it was not run."
verdict=$(perl -MJSON::PP -e '
  use strict; local $/; my $in = <STDIN>; my $d = eval { JSON::PP->new->utf8->decode($in) };
  if (ref $d ne "HASH" || ref $d->{tool_input} ne "HASH") { print "unreadable"; exit 0; }
  my $c = $d->{tool_input}{command}; if (!defined $c || ref $c) { print "allow"; exit 0; }
  my $ps = (defined $d->{tool_name} && !ref $d->{tool_name} && $d->{tool_name} eq "PowerShell") ? 1 : 0;
  my $SQ = chr(39); my $DQ = chr(34); my $BT = chr(96); my %var;
  my %harmless = map { $_ => 1 } qw(login logout help mcp completion features --version -v --help -h);
  my %shell = map { $_ => 1 } qw(bash sh zsh dash ksh eval cmd powershell pwsh wsl xargs busybox);
  my %wrap = map { $_ => 1 } qw(nohup env time command exec sudo timeout start call builtin winpty stdbuf nice setsid);
  my %own = map { $_ => 1 } qw(check plans limits resume);
  sub base { my $w = lc shift; $w =~ s{.*[/\\]}{}; return $w; }
  sub program { my $b = base(shift); $b =~ s/\.(cmd|exe|ps1|bat|com)$//; return $b; }
  # Splits a command line into simple commands, each a list of words with the quotes taken off.
  sub commands {
    my @ch = split //, shift; my (@cmds, @w); my ($cur, $has, $q, $i) = ("", 0, "", 0);
    my $word = sub { push @w, $cur if $has; $cur = ""; $has = 0; };
    my $end = sub { $word->(); push @cmds, [@w] if @w; @w = (); };
    while ($i < @ch) {
      my $x = $ch[$i]; my $n = $i + 1 < @ch ? $ch[$i + 1] : "";
      if ($q eq $SQ) { if ($x eq $SQ) { $q = ""; } else { $cur .= $x; } }
      elsif ($q eq $DQ) {
        if ($x eq $DQ) { $q = ""; }
        elsif (!$ps && $x eq "\\" && $n =~ /["\\\$`]/) { $cur .= $n; $i++; }
        elsif ($ps && $x eq $BT && $n ne "") { $cur .= $n; $i++; }
        else { $cur .= $x; } }
      elsif ($x eq $SQ || $x eq $DQ) { $q = $x; $has = 1; }
      elsif (!$ps && $x eq "\\" && $n ne "") { if ($n ne "\n") { $cur .= $n; $has = 1; } $i++; }
      elsif ($ps && $x eq $BT && $n ne "") { if ($n ne "\n") { $cur .= $n; $has = 1; } $i++; }
      elsif ($x eq "\$" && $n eq "{") { while ($i < @ch) { $cur .= $ch[$i]; last if $ch[$i] eq "}"; $i++; } $has = 1; }
      elsif ($x eq "\n" || $x =~ /[;&|(){}]/ || $x eq $BT) { $end->(); }
      elsif ($x =~ /[\s<>]/) { $word->(); }
      else { $cur .= $x; $has = 1; }
      $i++;
    }
    $end->(); return @cmds;
  }
  sub filled { my $w = shift; $w =~ s/\$\{(\w+)\}|\$(\w+)/ my $k = defined $1 ? $1 : $2; exists $var{$k} ? $var{$k} : $& /ge; return $w; }
  sub script { my $w = shift; return base($w) eq "cx.sh" || $w =~ /^\$\{?(env:)?cx\}?$/i; }
  sub runs { my @a = @_; return @a && !$own{lc $a[0]}; }  # a call of the script that would start a run
  sub starts {
    my ($line, $depth) = @_; return 0 if $depth > 6;
    for my $c (commands($line)) {
      my @w = map { filled($_) } @$c;
      for my $x (@w) {
        return 1 if $x =~ /\$\((.+)\)/s && starts($1, $depth + 1);
        return 1 if !$ps && $x =~ /$BT(.+)$BT/s && starts($1, $depth + 1);
      }
      while (@w) {
        if ($w[0] =~ /^(\w+)=(.*)$/s) { $var{$1} = $2; shift @w; next; }
        my $b = program($w[0]);
        if ($wrap{$b}) { shift @w; shift @w while @w && ($w[0] =~ /^-/ || ($b eq "timeout" && $w[0] =~ /^[0-9.]+[smhd]?$/)); next; }
        last;
      }
      next unless @w;
      my $first = shift @w; my $b = program($first);
      if ($b eq "codex") {
        my $ok = 0; for my $a (map { lc } @w) { if ($harmless{$a}) { $ok = 1; last; } next if $a =~ /^-/; last; }
        return 1 unless $ok;
      }
      elsif (script($first)) { return 1 if runs(@w); }
      elsif ($shell{$b}) {
        if ($b =~ /^(eval|xargs|wsl|busybox)$/) { return 1 if starts(join(" ", @w), $depth + 1); next; }
        while (@w) {
          my $o = shift @w;
          if ($o =~ m{^(-l?i?c|-command|-c|/c|/k)$}i) { return 1 if starts(join(" ", @w), $depth + 1); last; }
          next if $o =~ /^[-+]/;
          return 1 if script($o) && runs(@w);
          last;
        }
      }
    }
    return 0;
  }
  print starts($c, 0) ? "block" : "allow";' <<< "$raw" 2> /dev/null)
case "$verdict" in
  allow) exit 0 ;;
  block) refuse "This command would start Codex, so it was not run." ;;
  *) refuse "This command mentions Codex and could not be read by the stop check, so it was not run." ;;
esac
