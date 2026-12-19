#!/usr/bin/env bash
# Times cx.sh restart-check with many old runs on disk, as on a computer that has used the skill for months.
# Version 1.6.0 took 39.7 seconds with about 200 runs on Windows, and that was only found after the merge.
# On the Windows test machine this test took 17.0 seconds with the 1.6.0 script and 1.4 with 1.6.1 (first try 9.4: the
# process list is slow the first time, so the faster of two tries counts).
# Run: bash tests/speed-test.sh [runs] [seconds]   (200 runs and a limit of 8 seconds if left out)
# It uses the real list of processes, starts no Codex and writes only in a throwaway folder. CX: another cx.sh to time.
set -u
cx=${CX:-$(cd "$(dirname "$0")/.." && pwd)/skills/codex-handoff/cx.sh}; runs=${1:-200}; limit=${2:-8}
T=$(mktemp -d); export CODEX_HANDOFF_HOME="$T/home"; unset CODEX_HANDOFF_WORKTREES
# 20 tasks. Every run has the files a real one leaves. One run in ten ended inside the last 12 hours, and one in fifty was cut off.
perl -e 'my ($home, $runs) = @ARGV; my $now = time;
  for my $i (1 .. $runs) { my $d = sprintf "%s/runs/task-%02d", $home, $i % 20; mkdir $home; mkdir "$home/runs"; mkdir $d; my $p = sprintf "%s/run-%03d", $d, $i;
    my $age = $i % 10 == 0 ? 3600 : 86400 * (1 + $i % 30); my @f = ("-brief.md", "-run.txt", ".jsonl", ".md", "-exit.txt"); pop @f if $i % 50 == 0;
    for my $s (@f) { open(my $h, ">", "$p$s") or die "cannot write $p$s"; print $h $s eq "-run.txt" ? "build /work/task\n" : $s eq "-exit.txt" ? "0\n" : "x\n" x 50; close $h;
      utime $now - $age, $now - $age, "$p$s" } }' "$CODEX_HANDOFF_HOME" "$runs" || { echo "speed-test: could not make the runs"; rm -rf "$T"; exit 2; }
best=
for try in 1 2; do
  s=$(perl -MTime::HiRes=time -e 'printf "%.3f", time'); out=$(/bin/bash "$cx" restart-check 2>&1); rc=$?
  ms=$(perl -MTime::HiRes=time -e 'printf "%d", (time - $ARGV[0]) * 1000' "$s")
  grep -q 'cx: restart: ' <<< "$out" || { echo "speed-test: restart-check gave no usable answer (exit $rc):"; echo "$out" | head -20; rm -rf "$T"; exit 1; }
  echo "speed-test: try $try: $ms ms"; [ -n "$best" ] && [ "$best" -le "$ms" ] || best=$ms
done
rm -rf "$T"
echo "speed-test: restart-check with $runs runs took $best ms (the faster of 2), limit $((limit * 1000)) ms"
[ "$best" -le $((limit * 1000)) ] || { echo "speed-test: FAIL, too slow"; exit 1; }
