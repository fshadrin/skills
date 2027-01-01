# Job list: Codex works through written jobs while no Claude is running

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Off until the user turns it on for a project.

`jobs.sh` beside `cx.sh` takes the jobs one after another, or several side by side. For each job it makes a worktree and a branch `cx/<project>-<job>`, lets Codex build, commits there, runs the project's own check, has a fresh Codex chat review the result, and repairs up to two times. A reading job gets a second chat that tries to disprove the answer. It never pushes, merges or touches the user's checkout. Claude reads the results once per batch.

**What it can't promise.** The reviewer is Codex too, so there is no second model in the loop until Claude looks. On the first computer that ran such a list, 25 of 26 reviewed builds had a fault in the first review, and 16 still had one after one repair. That it saves Claude usage is expected, not measured. Never call a result finished before you looked at it.

## When it fits

A job fits when its brief says everything, its result can be checked with a command or by reading, and a wrong result costs only a deleted branch. Clear repairs, tests, clean-up, research in files and audits fit. Keep out: big decisions, risky changes (sign-in, payments, data changes, deploys), anything where the look or the voice counts, work that needs the network, a window or a device, and two jobs that change the same files unless one names the other in `After:`.

Offer the list once when the user has several such jobs and Codex has room. Turn it on only after a yes for this project, and a schedule only after its own yes: it starts Codex runs when nobody is there.

## Turn it on

```bash
J="${CLAUDE_SKILL_DIR}/jobs.sh"
bash "$J" on <repo-folder> [name]     # checks the repository and writes the settings, starts nothing
```

Everything is in `codex-handoff/jobs/`. `jobs/<project>/settings`, one `key: value` per line:

| Key | Meaning |
|---|---|
| `check` | The project's own test command. It runs in Codex's sandbox without network, first on the untouched start. If it fails there, results say `check not usable` |
| `setup` | Runs once in each new worktree before Codex, such as `npm ci`. It runs as the user, outside the sandbox, so show it to the user first |
| `until` | New jobs start only while less than this percentage of the week is used. 70 unless changed, at most 84 |
| `repairs`, `minutes` | Repairs per job (0 to 2), time limit for `setup` and `check` |

`jobs/settings` counts for the whole computer: `workers` (1 to 12, start with 1), `memory` (GB that must be free before another job starts beside one), `mindisk` (GB free on each disk), `hold` (a file or folder: while it exists no heavy job starts).

The start is the newest commit of the default branch on `origin`. Uncommitted and unpushed work is not in it. Say so to the user.

## Write a job

One file per job. Its name is the job's name: small letters, digits and dashes. Numbers in front give the order.

```
Kind: build
Why: one line for the report
---
Goal: ...
May change: ...

1. ...
2. ...

Answer each: 1-2
```

- `Kind: build` or `read`. Optional: `After: <job>` starts from that job's last commit once it ended `ok` or was marked `kept`. `Effort: medium`, `high` (default), `xhigh` or `max`. `Heavy: yes` or `no`: only one heavy job runs at a time. A build is heavy unless the line says no.
- Write the brief by step 3. Nobody answers questions, so name the files, what must not change, how to check, and what to do when something is missing. Leave out secrets.
- `bash "$J" add <project> <file>` refuses a job with missing lines or a used name and says why.

## Run

- `bash "$J" run` works until nothing can start. Start it in the background and don't watch it.
- `bash "$J" schedule show` prints the entry it would make. After the user's yes, `schedule on [minutes]` adds it to Windows Task Scheduler, launchd or cron, and `schedule off` removes it. On a laptop, Windows may hold a scheduled start back while it runs on battery.
- Tried with real jobs on Windows only, also started by Task Scheduler. On a Mac or Linux, watch the first scheduled start and read `log.txt` in the `jobs` folder.
- Before each job the script asks Codex itself how much is used. An unclear answer starts nothing. A started job may finish up to 84%.
- **Codex's limit** pauses the list. `status` names what to resume. Only the user decides that, as in step 5. Never resume by yourself and never assume a reset.
- Two jobs in a row that could not be done or judged pause that project. Find the cause before `resume <project>`.
- `pause` stops everything after the present step, `pause <project>` and `off <project>` after the present job. `resume` and `on` undo them. Nothing is deleted.

## Look at the results, once per batch

1. `bash "$J" status`: the first line says what it does, what it waits for and how many results wait for you.
2. `bash "$J" report <project>`: every result nobody looked at, with branch, commit and open faults. For `open faults`, read the newest `review-...md` in the folder named there.
3. For each build read the diff against its start, run the project's tests yourself (step 6), and decide. `ok` means Codex found nothing more, not that it is right. Small leftovers: repair them yourself. Larger ones: a new job with `After:`.
4. `bash "$J" looked <project> <job> kept|partly|dropped "one line why"`. Mark honestly: these lines are the only record of whether the list is worth it.
5. Merge kept work the way the project does it. Then `bash "$J" clean <project>` removes worktrees of jobs you marked. Branches and reports stay, and a worktree with uncommitted files stays too. Files that Git ignores go with it.

A job that ended `cut off` was interrupted while Codex was writing. Its half-done work stays in the worktree. `again <project> <job>` puts a failed job back under a new name.
