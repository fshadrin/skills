#!/usr/bin/env bash
# Tests job.sh with a pretend Claude and a throwaway repository. bash job-test.sh <path to cx.sh>
set -u
here=$(cd "$(dirname "$0")" && pwd); cx=${1:?path to cx.sh}
t=$(mktemp -d); t=$(cd "$t" && { pwd -W 2>/dev/null || pwd -P; }); trap 'rm -rf "$t"' EXIT
pass=0; fail=0
ok() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $1"; sed 's/^/   | /' "$t/out" | tail -n 5; fi; }
mkdir -p "$t/safe" "$t/shared" "$t/codexhome/sessions/2026/01/01" "$t/home/.claude/projects/x" "$t/home/.local/bin"
cp "$here/job.sh" "$t/safe/job.sh"
g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }
g init -q --bare "$t/remote.git"; g init -q "$t/repo"
git -C "$t/repo" config core.autocrlf false; git -C "$t/repo" config user.name t; git -C "$t/repo" config user.email t@example.com
echo a > "$t/repo/a.txt"; git -C "$t/repo" add -A; git -C "$t/repo" commit -qm first; git -C "$t/repo" remote add origin "$t/remote.git"; git -C "$t/repo" push -q origin HEAD:main
cat > "$t/home/.local/bin/claude" <<'S'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$STUB/args"; cat > "$STUB/ask"; pwd > "$STUB/pwd"; echo "key=${ANTHROPIC_API_KEY-none}" > "$STUB/env"; echo scribble > scribble.txt
id=; p=; for a in "$@"; do case "$p" in --session-id|--resume) id=$a ;; esac; p=$a; done
echo "{\"type\":\"assistant\",\"requestId\":\"r$RANDOM$RANDOM\",\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%S.000Z)\",\"message\":{\"id\":\"m$RANDOM$RANDOM\",\"model\":\"claude-opus-5-6\",\"usage\":{\"input_tokens\":10,\"cache_creation_input_tokens\":20,\"cache_read_input_tokens\":300,\"output_tokens\":4}}}" >> "$HOME/.claude/projects/x/$id.jsonl"
[ ! -e "$STUB/slow" ] || { rm "$STUB/slow"; exit 124; }
echo x >> "$STUB/calls"; cat "$STUB/reply"; exit "$(cat "$STUB/rc" 2>/dev/null || echo 0)"
S
chmod +x "$t/home/.local/bin/claude"
# Git Bash splits PATH at the colon of D:/, so the pretend Claude needs its /d/ form; without it the real one would run.
stub=$(cd "$t/home/.local/bin" && pwd); [ "$(PATH="$stub:$PATH"; command -v claude)" = "$stub/claude" ] || { echo "the pretend Claude is not first on PATH"; exit 1; }
reply() { perl -MJSON::PP -e 'print encode_json({is_error=>JSON::PP::false,result=>"looked\n$ARGV[0]",modelUsage=>{($ARGV[1]//"claude-opus-5-6")=>{}}})' "$@" > "$t/reply"; }
job() { HOME="$t/home" STUB="$t" CODEX_HOME="$t/codexhome" ANTHROPIC_API_KEY=k START_CX="$cx" START_SEND="${send:-yes}" START_REPO="$t/repo" START_JOBS="$t/jobs" START_SHARED="$t/shared" CODEX_THREAD_ID="${chat:-}" PATH="$stub:$PATH" bash "$t/safe/job.sh" "$@" > "$t/out" 2>&1; }
field() { tail -n 1 "$t/shared/pieces.csv" | tr -d '\r' | cut -d, -f"$1"; }
echo "date,task,batch,start,minutes,budget,lead,builder,reviewer,found,confirmed,repairs,handed_over,codex_runs,codex_fixes,codex_minutes,codex_tokens,claude,claude_new_in,claude_cached_in,claude_out,claude_shared,version" > "$t/shared/pieces.csv"
usage() { echo "{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"total_token_usage\":{\"total_tokens\":$2}}}}" >> "$t/codexhome/sessions/2026/01/01/rollout-x-$1.jsonl"; }

job begin ../x; ok "a bad name is refused" '[ $? = 2 ] && [ ! -e "$t/jobs" ]'
job check none; ok "an unknown job is refused" 'grep -q "not started" "$t/out"'
# A clean job.
chat=chat-one; job begin one; ok "begin" '[ -f "$t/jobs/one/a.txt" ] && grep -q "work in" "$t/out"'
job check one; ok "no brief" 'grep -q "write the brief" "$t/out"'
echo "Goal: b" > "$t/jobs/one-brief.md"
job check one; ok "nothing changed" 'grep -q "nothing was changed" "$t/out"'
echo b > "$t/jobs/one/b.txt"; echo s > "$t/jobs/one/.env"
job check one; ok "a secret file stops it" 'grep -q "may hold secrets" "$t/out" && [ -z "$(git -C "$t/jobs/one" diff --cached --name-only)" ]'
rm "$t/jobs/one/.env"; echo '{"is_error":true,"result":"limit"}' > "$t/reply"
job check one; ok "a failed check is not a result" 'grep -q "did not finish" "$t/out" && [ ! -e "$t/safe/home/runs/start-one/result-1.txt" ]'
job "done" one; ok "not done without a check" 'grep -q "not checked" "$t/out" && [ "$(wc -l < "$t/shared/pieces.csv")" = 1 ]'
reply "**RESULT found=0 checks=pass**"; job check one
ok "the check runs" 'grep -q "job: checked" "$t/out" && [ -f "$t/jobs/one-check-1.md" ]'
ok "the right model, no plugins" 'grep -qx claude-opus-5-6 "$t/args" && grep -qx -- --safe-mode "$t/args" && grep -q "Goal: b" "$t/ask"'
ok "a check that broke off goes on in its session" 'grep -qx -- --resume "$t/args"'
ok "no key reaches Claude" 'grep -qx key=none "$t/env"'
ok "Claude works in its own copy" 'grep -q "safe/check/one" "$t/pwd" && [ ! -e "$t/jobs/one/scribble.txt" ]'
job send one; ok "not sent before done" 'grep -q "only a finished job" "$t/out"'
usage chat-one 500; usage chat-one 1200
echo c > "$t/jobs/one/c.txt"; job "done" one; ok "a change after the check blocks done" 'grep -q "changed after" "$t/out"'
rm "$t/jobs/one/c.txt"; job "done" one; ok "done" 'grep -q "job: recorded" "$t/out" && [ "$(wc -l < "$t/shared/pieces.csv")" = 2 ]'
ok "the line" '[ "$(field 3)" = codex-start ] && [ "$(field 8-13)" = codex,claude,0,0,0,no ] && [ "$(field 14-17)" = 1,0,n/a,1200 ]'
ok "Claude tokens counted" '[ "$(field 19)" != n/a ] && [ "$(field 19)" -ge 30 ] && [ "$(field 20)" -ge 300 ]'
job "done" one; ok "done only once" 'grep -q "is finished" "$t/out" && [ "$(wc -l < "$t/shared/pieces.csv")" = 2 ]'
send=no; job send one; ok "job.ps1 can't push" 'grep -q "use send.ps1" "$t/out"'; send=
job send one; ok "sent" 'git -C "$t/remote.git" rev-parse -q --verify cx/start-one >/dev/null'
job begin again; ok "one job per chat" 'grep -q "already did a job" "$t/out"'
# Faults, one of them wrong, then repaired.
chat=chat-two; job begin two; echo "Goal: c" > "$t/jobs/two-brief.md"; echo c > "$t/jobs/two/c.txt"
reply "RESULT found=2 checks=fail"; job check two; job "done" two; ok "faults block done" 'grep -q "repair them" "$t/out"'
job check two; ok "answers first" 'grep -q "answers.md" "$t/out"'
echo "F1 fixed, F2 wrong because" > "$t/jobs/two-answers.md"; echo d > "$t/jobs/two/c.txt"
reply "RESULT open=0 withdrawn=1 checks=pass"; job check two; ok "the same Claude looks again" 'grep -qx -- --resume "$t/args" && grep -q "F2 wrong" "$t/ask" && [ ! -e "$t/safe/check/two/x" ] && [ "$(cat "$t/safe/check/two/c.txt")" = d ]'
job check two; ok "no third check" 'grep -q "both checks are used" "$t/out"'
job "done" two; ok "the repaired line" '[ "$(field 10-13)" = 2,1,1,no ]'
ok "no Codex record gives n/a" '[ "$(field 17)" = n/a ]'
# Still open: only stop ends it.
chat=chat-three; job begin three; echo G > "$t/jobs/three-brief.md"; echo c > "$t/jobs/three/c.txt"
reply "RESULT found=1 checks=pass" claude-fable-5-2; job check three; ok "a wrong model is named" 'grep -q "WRONG MODEL" "$t/out"'
echo F1 > "$t/jobs/three-answers.md"; echo e > "$t/jobs/three/c.txt"; reply "RESULT open=1 withdrawn=0 checks=pass"; job check three
job "done" three; ok "an open fault blocks done" 'grep -q "not finished" "$t/out"'
job stop three "too hard, sorry"; ok "stop is recorded" '[ "$(field 3)" = codex-start-stopped ] && [ "$(field 13)" = yes ]'
job send three; ok "a stopped job is not sent" 'grep -q "only a finished job" "$t/out"'
# Out of time: the same session is asked for what it has, and that alone can't finish a job when the checks didn't run.
chat=chat-six; job begin six; echo G > "$t/jobs/six-brief.md"; echo c > "$t/jobs/six/c.txt"; touch "$t/slow"
reply "RESULT found=0 checks=notrun"; job check six
ok "time up asks for what there is" 'grep -q "time is up" "$t/out" && grep -q "Run nothing more" "$t/ask" && grep -q "^RESULT found=" "$t/ask" && grep -qx -- --resume "$t/args" && grep -q "checks=notrun" "$t/out"'
job "done" six; ok "checks that did not run block done" 'grep -q "not finished" "$t/out"'
rm -rf "$t/safe/home/runs/start-six"
# Unreadable last line.
chat=chat-four; job begin four; echo G > "$t/jobs/four-brief.md"; echo c > "$t/jobs/four/c.txt"
reply "all good"; job check four; job "done" four; ok "an unreadable result blocks done" '[ "$(wc -l < "$t/shared/pieces.csv")" = 4 ]'
job stop four unreadable; ok "stop after it" '[ "$(field 10)" = n/a ]'
# Other columns in the shared file.
chat=chat-five; job begin five; echo G > "$t/jobs/five-brief.md"; echo c > "$t/jobs/five/c.txt"; reply "RESULT found=0 checks=pass"; job check five
sed -i.bak '1s/$/,new/' "$t/shared/pieces.csv"; n=$(wc -l < "$t/shared/pieces.csv"); job "done" five; ok "other columns are left alone" 'grep -q "other columns" "$t/out" && [ "$(wc -l < "$t/shared/pieces.csv")" = "$n" ]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
