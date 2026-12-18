# When a run fails

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

Read that run's `<name>-exit.txt`, `<name>-stderr.txt` and the last events in `<name>.jsonl`, then:

- **Not signed in:** ask the user first, because `codex login` replaces any sign-in that is stored, even one Codex doesn't show. With their OK, start it with the program the script named and let them finish in their browser. Stop until it's done.
- **Sign-in unclear, or a settings problem:** stop, tell the user what the script said and find the cause. Don't change their Codex settings without their OK.
- **Signed in with an API key:** those runs are billed per use, not covered by the ChatGPT plan, so the script refuses. Tell the user and let them choose to sign in with ChatGPT. Never remove a login yourself.
- **Model or effort refused:** tell the user the exact reason Codex gave (the plan, an outdated Codex, a wrong name). Change the model (`CX_MODEL`) or lower the effort only with their OK.
- **Failed with an error you don't know:** read `<name>.jsonl` before any retry. The script knows a reached limit from Codex's own messages and from how Codex classed the failed turn in its session file. If neither was there and the error still reads like a limit, a budget or a request for access, treat it as "Limit reached" and tell the user that the script did not save a stop.
- **Timed out (exit 124 or 137) or hung:** find the hanging command before retrying. Never rerun blindly. Then clear stuck processes (below).
- **Sandbox refused something:** `codex exec` rejects every approval request at once, since no one is there to answer. Tell the user what was refused. Don't widen permissions on your own.
- **No `turn.completed` event, or an empty answer file:** treat the run as incomplete, whatever the summary says.

"Limit reached" is in `SKILL.md`, step 5.

## Stuck processes

A timeout may stop only the top process, above all on Windows. Test runners, esbuild and dev servers that Codex or the tests started keep running, hold file locks and block worktree removal.

- **Every command gets a time limit**, including Claude's own test runs. Use the test runner's own timeout too (for example `--test-timeout=20000`).
- **After every Codex run and every test run, whether it passed or failed**, list leftovers. On Windows (PowerShell):
  `Get-CimInstance Win32_Process | ? { $_.ProcessId -ne $PID -and $_.CommandLine -match '<worktree folder name>([\\/"'' ]|$)' } | select ProcessId,ParentProcessId,Name,CreationDate,CommandLine`
  On a Mac or Linux: `ps -axo pid,ppid,lstart,command | grep '<worktree folder name>' | grep -v grep`
  Stop one with `Stop-Process -Id <id> -Force` (Windows) or `kill <id>` (Mac, Linux) only if all three are true: its command line holds this task's worktree, it started after this run began, and it's a test runner, build tool, dev server or Codex process. Check its creation time again just before stopping it. Never stop an editor, terminal or anything uncertain: report it instead.
- A process started with a relative path won't show up here. If the worktree won't delete and the list is empty, report that rather than guessing.
- **Leftovers from somewhere else** (another worktree or the main checkout): report them to the user with their start times, and stop them only after their OK.
- **Before `git worktree remove`**, run the list again. A worktree that won't delete usually still has a process holding it.
