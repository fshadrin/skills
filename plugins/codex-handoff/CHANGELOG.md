# Changes

What changed in each version of codex-handoff, newest first. Dates are the day the version reached `main` (UTC).

## 1.21.1 (2027-01-01)

- **The job list works when the codex-handoff folder is a link.** On Windows, with that folder behind a junction or link, every job ended at once with "work folder changed". No Codex run was started and nothing was lost. If you made a schedule with 1.21.0 in that setup, run `schedule off` with 1.21.0 before you update and `schedule on` after it. `clean` leaves worktrees that 1.21.0 made in that setup, so remove those with `git worktree remove`.
- The Korean and Russian texts about the job list are clearer and closer to the English one.

## 1.21.0 (2027-01-01)

- **New and off by default: a job list.** You or Claude write down jobs, and Codex builds, checks, reviews and repairs them while no Claude is running. Each job gets its own branch and folder. Nothing is pushed or merged, and you look at the results yourself. It can run up to 12 jobs side by side while the computer has room, start by itself on a schedule after your OK, and clear away what you looked at. Nothing changes until you turn it on for a project. New command: `/codex-handoff:jobs`.
- **A strict usage check for work that nobody watches.** `cx.sh may-start <percent>` asks Codex itself how much of the week is used, without running a model. It says yes only when the answer is clear and below your number. `CX_UNTIL=<percent>` in front of a run applies the same check. Ordinary runs work as before.

## 1.20.1 (2026-12-31)

- **The restart check no longer says SAFE.** It says that it found no active Codex run, that this is no guarantee, and that you should look in the Codex app and other terminals before you restart. When the processes can't be listed, it calls itself a limited check. Nothing on a computer can prove that no Codex run is working: a run in the app or one started in an unusual way can be missed. `WAIT`, the lists below it and the exit codes stay the same.

## 1.20.0 (2026-12-31)

- **An open chat now learns that a newer version is installed.** A chat keeps calling the version it started with, also after an update. `read`, `build`, `fix` and `limits` now say so in one line, with the path to use from the next call on. The running call goes on unchanged. `CX_PIN=1` leaves the line out.
- **Saving a mode can no longer damage `plans.md`.** Only one exact mode name is accepted. The new file is checked before it replaces the old one, and when another program changed `plans.md` meanwhile, nothing is written and you are asked to try again.
- **Reviews of runs named `1` and `001` are kept apart** in the records.
- **"Every changed file is named" is only said when it is true.** An answer without a real reason, or a file name that fits more than one changed file, no longer counts.

## 1.19.3 (2026-12-30)

- **A review can no longer go on in the builder's own chat by mistake.** Only `fix` takes a session ID. `read` and `build` with an extra argument, and `fix` without a session ID, now stop before anything starts.
- **Work that had begun is not started a second time after an account change.** When a run moves to the other account and its conversation can't be resumed there, a new one starts only if Codex says that the conversation doesn't exist and nothing had begun. In every other case the run stops, keeps its files and logs, and tells you to check the work first. The same goes for a conversation that could not be copied.
- The guides (English, Korean, Russian) now say exactly what happens at a limit with two accounts, what the restart check can't see (open chats in the Codex app), that the line above the message box can show the first words of a message from another project, and that setup doesn't look for secrets.
- At 85% of Codex's week the skill always asks first, also when the script would allow the run because the other account has room.

## 1.19.2 (2026-12-30)

- **With two accounts, a used-up one is no longer picked again too early.** The note that an account is out now goes away only when a newer usage reading shows room. Before, an older reading, an old `resume` or a second run finishing at the same time could clear it.
- When that note cannot be saved, the run says so.
- A run that goes on with the other account no longer carries the first account's usage numbers over, also when Codex wrote them in an unusual form.
- **No lines get lost in the records.** Two tasks that finish at the same moment no longer overwrite each other's lines in `runs-log.csv`, `review-results.csv` and `pieces.csv`, and a failed upgrade of an old log leaves it as it was.
- **A task is recorded once.** When `piece done` was interrupted, running it again finishes the job without a second line. Tasks in nested run folders with the same last name are kept apart: they are now recorded with their path, such as `a/todo`.
- When a run cannot be handed over completely after a limit, it stops with a message. Before, Codex could start with half an instruction.
- Without GNU `timeout`, a command that could not be started under its time limit now gives an error.

## 1.19.1 (2026-12-30)

- **`cx.sh limits` answers much sooner on a computer with many Codex sessions.** It read every session file of the last 8 days in full. With about 2,550 files on a busy Windows computer that took 136 seconds, and each run waits for the same reading before and after. Now it reads only the end of each file, and in full only the files that were still in use around the time of the newest record found. What it prints is the same.
- The speed estimate no longer goes missing when Codex saves a new record while `limits` is still reading.

## 1.19.0 (2026-12-30)

- **Plan the week across both subscriptions.** Save Claude's weekly reading with `cx.sh claude-week`. When both plans are running short, steps 1 and 2 leave urgent work with Codex and let the rest wait. The effect on usage hasn't been measured yet.
- **A promised reset can give Codex more room.** `cx.sh announced` saves the provider's deadline and link. Near that deadline steps 1 and 2 can wait until 85% is used. The 85% question and the stop stay in place.
- `cx.sh limits` estimates when Codex will reach its next spending levels and counts early resets seen on this computer. Plan on the normal reset even when an early one has been promised.

## 1.18.0 (2026-12-30)

- **The skill's text is a third shorter.** `SKILL.md` went from 58 KB to 39 KB, so every chat that uses the skill reads less. The rules are the same. Two parts that only some tasks need moved to files of their own: Planner mode (`references/planner.md`) and repair rounds (`references/repairs.md`).
- **No run starts after Codex was stopped.** A run that was still getting ready when another one reached the limit started anyway. The stop is now checked again at the very moment Codex is started, also when a run changes accounts.
- **A run name can't be used by two runs at once.** Two runs with the same name, started at the same moment, wrote over each other's answer. Now only the first one starts.
- **A failed comparison is no longer reported as "changed no file".** When Git can't compare a repair round, the script says so.
- Two usage records of the same moment, one written with fractions of a second, are now read as the same time, so a reached limit isn't missed. A comma in a task's folder name no longer breaks the records; it is written as `%2C` there.
- The guides say what a copied skill lacks compared with the whole plugin, which commands update it, and what the automatic tests cover. The Korean and Russian guides now also describe the setting that lets Codex use its week faster.

## 1.17.0 (2026-12-29)

- **A build brief can name the files it may change.** With one line such as `May change: README.md, src/`, the script compares the worktree before and after the build and names every other file that was added, changed or deleted. It only tells: nothing is undone and the run's exit code stays the same. A line it can't use (empty, more than one, a full path, a path with `..`) stops the run before Codex starts. Briefs without the line work as before.
- The line has to start with exactly `May change:`. Files that Git ignores are compared too, so add folders that the build or its tests fill, such as `node_modules/`. In a large worktree the comparison takes time: 3,000 files took 20 seconds on a busy Windows computer. Changes made through a folder link are not seen.

## 1.16.0 (2026-12-29)

- **Codex can use its week faster when Claude is the one running out.** A new optional line in `plans.md`, `codex_run_to: 70`, lets Codex run ahead of pace until that percentage of its week is used. From there the pace rule applies again, and the stops at 85% and 100% are unchanged. Before, Codex stopped building or planning as soon as it was 10 points ahead of the clock, which moved work to Claude even when Claude's plan was the one under pressure.
- **Two lanes: Codex can build the clear jobs.** With `clear_jobs: codex`, Codex builds a clear job whole from one brief, and one fresh Claude subagent checks it by running it. Jobs that need the conversation, a window or a device stay with Claude, and so does everything when Codex isn't at step 0. Big, risky and creative work is unchanged. That this saves Claude usage is expected, not measured: `pieces.csv` records these jobs, so it can be checked.
- **Less handling of Codex, in every mode.** While a run is going, Claude makes no status calls and doesn't read its log; it reads the report once at the end. A new task gets a new session. In one measured morning, calls that dealt with Codex were up to 46% of Claude's use on a computer, most of that for storing and re-reading long conversations.
- Without the two lines in `plans.md` the first two points change nothing. Taking a line out undoes it.

## 1.15.0 (2026-12-29)

- **Two lanes: a clear job stays whole.** Five questions decide whether a job is clear, and any doubt means it isn't. Then Claude builds it alone and Codex reviews it once. It isn't cut to fill Codex's lane, and there is no plan run. A second review runs only when a repair changed normal use. Big, risky and creative work is unchanged, and so are the other modes. The reason is one test with one run of each setup: equal results, in 10 minutes for Claude alone against 22 for two lanes and 39 with Codex's plan and reviews. That test didn't include this exact way of working, so its effect is still to be measured: these jobs are recorded in `pieces.csv` with the word `clear-job`.

## 1.14.0 (2026-12-29)

- **Every finished task is recorded, whoever built it.** `cx.sh piece start` and `cx.sh piece done` write one line per task to `pieces.csv`: the modes, who built and reviewed it, the first review's findings, the repairs, the time, and the tokens Codex and Claude used. `runs-log.csv` knows only Codex's runs, so work Claude built couldn't be compared with work Codex built.
- Claude's tokens are added up from the session's own record on the computer, its subagents' included. Only the token counts are read. The figure is marked as shared when the same session worked on more than one task at that time, and is `n/a` when another session started the task.
- Claude runs both commands itself. A task without a start isn't recorded afterwards.

## 1.13.0 (2026-12-29)

- **See whether Codex is working, in every chat.** While Codex works on anything, a line above the message box names the project, the job, how long it has been going and its helpers. **Details** opens the control panel, **Hide** removes the line from that chat.
- The panel's "Working now" is at the top and lists every job on the computer, in all projects and for both accounts: runs Claude started, and chats in the Codex app with their helpers. When there is none, it says so. A job without a sign of life for 10 minutes is marked, and after 2 hours it is no longer listed.
- It reads Codex's own session files every 20 seconds. No program is started and no tokens are used. Before, the panel looked for unfinished runs in codex-handoff's folder: it missed the Codex app, listed reviews that were recorded by hand as running, and was slow with thousands of runs.
- `cx.sh panel` no longer prints `running` lines.

## 1.12.0 (2026-12-29)

- **New budget mode: Two lanes,** for a large Claude plan together with a large ChatGPT plan. Claude and Codex build separate pieces at the same time, and the model that didn't build a piece reviews it. Codex's lane closes while its week is ahead of pace. A problem that survives two repairs goes to the other model, every piece gets a fresh session, and each batch ends in something the user can open. How it works: `references/two-lanes.md`. Its effect on quality, speed and usage isn't measured yet.
- **A problem that survives two repairs gets a new approach first, in every mode.** It is written down in a few sentences and checked by a fresh reader before the code is touched again. This is a rule for Claude; the script doesn't enforce it, and its effect isn't proven.
- `cx.sh plans`, `cx.sh set`, `/codex-handoff:mode` and the control panel know the new mode. Saved modes stay as they are.

## 1.11.0 (2026-12-26)

- **The report is checked by the script.** A brief for a `build` or `fix` run now has a line such as `Answer each: 1-9, C1-C4` that names its numbered points. The script tells Codex to end its report with one line per point (done or not, the files, what was run to see it), and says after the run which points have no answer, aren't done or name no check. Without that line the run is refused before it costs anything; `Answer each: none` is for work that can't be answered point by point. The script reads the form of the answers. Whether they are true is still for Claude to check.
- **A wrong finding may be skipped.** In a fix round Codex may answer `skipped` with the evidence, instead of changing code that was right. Claude judges that evidence.
- **A repair changes nothing else.** The script saves each fix round's own changes as `<name>-changes.diff` and names every changed file that no answer names (a skipped finding explains no change). Claude reads that diff before the review and takes out what belongs to no finding.
- A review or plan-check brief may have an "Answer each" line too. It isn't required there.
- `runs-log.csv` has two new columns: `version`, the plugin version that ran, and `answers`, such as `7/9`. Earlier lines get `n/a`.

## 1.10.0 (2026-12-26)

- At most two plan checks per task. If the second still says `STOP`, Claude takes the open points to the user instead of asking for another. Before, plan checks had no limit. Except for Big decisions and risky changes, points that are only about input the task rules out are noted as out of scope and the work goes on.
- The one-line summary at the start names how many Codex runs the task should take. At twice that number Claude stops, says what was spent and what is open, and waits for the user.
- The brief has two new lines: "Cases" (twice, late, in another order, interrupted, old data, half there) and "Must agree with" (other places that hold the same rule, number or text). A task is split only where its parts can be built and checked separately.
- Each fix round asks for the cause of every problem, the same fault elsewhere in the change, and a test that fails without the fix, from the first round on.
- The brief numbers its requirements, and the builder's report answers each one: where it was done and how it was checked, or that it wasn't. Claude holds that list against the brief before any review. With more than about 10 requirements, Claude looks for a way to split the task.
- Every fix brief lists what earlier rounds fixed, with their tests or checks, to be run again. When the same rule is repaired a second time, the builder first lists every state the rule must handle.
- The rules above are text for Claude. The script doesn't count plan checks or the expected size.
- Fixed: in a session that was resumed after a plugin update, a plain `codex` command could hang without end, because the stand-ins of two versions handed over to each other. The current version now skips other stand-ins, and the session start keeps its own first on the PATH, also when Claude Code has more than one environment file for the session. Known limit: an old environment file that can't be written stays as it is, so there the hang is still possible. `cx.sh` was not affected.

## 1.9.2 (2026-12-25)

- With a second ChatGPT account: an account that hit its 5-hour limit is used again once those 5 hours have reset. Before, that only worked when its last usage record read a full 100%. At 98%, for example, the account stayed out until its week reset.

## 1.9.1 (2026-12-24)

- With a second ChatGPT account that comes first and has another plan, `cx.sh plans` no longer says that the user's plans changed. The plan saved in `plans.md` is compared with the main account's.

## 1.9.0 (2026-12-24)

- A control panel in Claude Code, opened with `/codex-panel`: Codex's usage and reset time, the modes with a button for each, runs in progress, the latest runs, and the last seven days. In English and Korean, with a button to switch. It needs Claude Code 2.1.286 or later; an older version loads the rest of the plugin without it.
- A mode pressed for "This chat" reaches Claude with the user's next message. A mode pressed for "Every project" is saved in `plans.md`. Letting a stopped Codex run again takes two presses. With a second ChatGPT account, buttons choose which one runs use first.
- `cx.sh set budget|lead <mode>` saves one mode in `plans.md`. `cx.sh panel` prints the panel's facts for a program to read; it stops nothing and saves nothing.

## 1.8.0 (2026-12-24)

- Optional second ChatGPT account of the user's own, signed in to a Codex folder of its own. The line `codex_backup: <full path of that folder>` in `plans.md` turns it on, and `codex_first: main | backup` says which account runs use first. Runs use the other account when that one is out, and return once it has room again: a newer usage record shows it, or its reset time passed 5 minutes ago or more. The run that follows is the test, and the same reset time is not tried twice. Without the lines nothing about accounts changes.
- A run that hits one account's limit goes on with the other one in the same call: in the same conversation, copied to the other account's folder, or where that account can't read it, in a new one with the brief, the last messages and the work so far. Codex is told to check what is already done and redo nothing finished. Exit 4 is for the cases where the run can't go on by itself.
- When a build or fix run hits the limit, its work, new files too, is saved as a commit under `refs/codex-handoff/<task>/<run>`, also with one account. The branch, the index and the files are not touched, and env files are left out.
- A fix run goes on with the newest copy of its session, whichever account it ran on.
- While the other account has room, a high use of the one in use (ahead of pace, or 85%) neither blocks a run nor moves work to Claude.
- Codex stops only when both accounts are out, and that stop still waits for the user.
- `cx.sh account` says which account runs use. `cx.sh account main` or `backup` puts one first, only after the user says so, and `cx.sh account auto` ends that.
- `cx.sh limits` shows both accounts. `cx.sh check` checks both sign-ins.
- `runs-log.csv` has an `account` column: `main` or `backup`. Older lines get `n/a`.
- `references/backup-account.md` says how to set it up and what to tell the user first: OpenAI's Terms of Use tell users not to "circumvent any rate limits or restrictions", and OpenAI has not said whether a second paid account of the user's own counts.

## 1.7.2 (2026-12-21)

- The script refuses a `build`, `read` or `fix` run when `CX_CLAUDE` is not set, so every line of `runs-log.csv` says which Claude model worked with Codex. Before, such a line said `n/a`. `CX_CLAUDE=none` is for a run no Claude session is part of.

## 1.7.1 (2026-12-20)

- One `runs-log.csv` when sessions on different versions write to it. A session still open on a version from before a column was added sets the whole log aside on each of its runs (`runs-log-before-<time>.csv`). The script now puts such a file back into the log in order of date, with `n/a` in the newer columns.
- A log that a newer version gave more columns is kept and written to, with `n/a` in those columns. Before, it was set aside.
- A session on an older version still sets the log aside on its own runs until it is restarted. The next run on this version puts the file back.

## 1.7.0 (2026-12-19)

- The models Anthropic places above Opus (Fable and Mythos) are named as part of "Opus or stronger".
- A fresh Claude reviewer always starts on the model saved as `claude_model`, also when the session runs a stronger one.
- The one-line summary always names the session's Claude model.
- `runs-log.csv` has a `claude` column, filled from `CX_CLAUDE`.
- Follow-up reviews check the fix and not the whole change again, and run at `high` effort unless `CX_EFFORT` is set. The first review stays at `xhigh`.
- A lessons file per project, `lessons/<project>.md` in the codex-handoff folder, holds confirmed review findings that could come back. Its lines go into every brief.
- `cx.sh findings` records what each review found and how much was confirmed, in `review-results.csv`.
- The script's last line shows the tokens a run used.

## 1.6.1 (2026-12-19)

- `cx.sh restart-check` reads all run folders in one pass. With about 200 runs on Windows it took 39.7 seconds in 1.6.0.

## 1.6.0 (2026-12-18)

- New: `cx.sh restart-check [hours]` and the command `/codex-handoff:restart-check`. They say whether a Codex run is in progress, so that restarting the computer or Claude would cut it off, and which tasks to pick up afterwards. The check covers Codex runs only and changes nothing.

## 1.5.0 (2026-12-18)

- New lead mode, Planner: Codex plans what isn't obvious and reviews, Claude builds and tests.
- Optional `codex_out: carry-on` in `plans.md`: when Codex's limit is reached, ordinary work continues with Claude alone and is marked as not reviewed by Codex. Big, risky and creative work still waits for the user.
- `SKILL.md` is shorter. Nine reference files hold the cases that don't come up in every job.
- While Codex is stopped, a plain `codex` command from Claude's shell is refused. This is a reminder, not a lock.
- A session opens with one line when Codex is stopped or its usage is worth knowing.
- New commands: `/codex-handoff:limits`, `/codex-handoff:plans`, `/codex-handoff:mode`.
- `runs-log.csv` has a `tokens` column.

## 1.4.0 (2026-12-18)

- On first use Claude asks which Claude and ChatGPT plans the user has and which runs out first, suggests modes that fit, and saves the answer in `plans.md`. `cx.sh plans` prints and checks it.
- The split follows the Claude model the session runs on.
- `cx.sh limits` shows Codex's usage and a step that says how careful to be with it.
- A reached limit is saved: `codex-stopped.md` blocks every run until `cx.sh resume`, which is only for after the user's OK. A reset time that has passed counts as unknown, never as a reset.
- The script refuses fix and review runs past the mode's number of rounds unless the user allows one more.
- `runs-log.csv`: one line per run.

## 1.3.2 (2026-12-17)

- Optional settings: `CODEX_HANDOFF_HOME` moves runs, worktrees and the log, and `CODEX_HANDOFF_WORKTREES` moves only the worktrees.
- Run and worktree folders reached through a link or a Windows junction work, including one to another drive.

## 1.2.0 (2026-12-17)

- codex-handoff moved to `fshadrin/skills`. Installs from `fshadrin/codex-handoff` keep working and updating. See [MOVED.md](MOVED.md).
