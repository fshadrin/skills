# Changes

What changed in each version of daily-review, newest first. Dates are the day the version reached `main` (UTC).

## 0.3.7 (2027-01-01)

- **`approve --in` can no longer write outside the folder you name** through a link to another drive. On Windows it did so when a folder below that link already existed. Such a change is now refused, as it already was for other links.
- **A proposal for daily-review's own folder is refused** also when the path reaches that folder through a link.

## 0.3.6 (2026-12-31)

Only the guides change; the script stays the same.

- **They say more exactly what is written without asking.** The review saves its own records by itself. Only the proposed change waits for your yes.
- **They name the limits of a yes.** A proposal can name files outside the project, and `--in` does not redirect those. If a write fails halfway, the files written before it stay.
- **They name what undo cannot do:** changes without files, and files added by older versions, are taken back by hand. Dropping a change does not undo it.
- **They say that the records are private:** the facts can hold parts of commands, errors and messages, and a proposal holds full copies of the files it changes.
- On Windows, install Git Bash before the setup. Without it the plugin cannot show a message.

## 0.3.5 (2026-12-31)

- **A plugin list that cannot be read no longer looks like removed plugins.** The review says once that the list was unavailable, keeps the last good record and goes on. The report on unused tools stops instead of replacing the previous one.
- **Cancelled GitHub runs no longer count as failures.** The facts and the weekly numbers keep confirmed failures, cancelled runs and runs that could not be checked apart. The five newest runs that GitHub marks as failed are looked up. Failures counted by an older version are named as such.
- **Repairs named after a part are counted,** such as `login: fix the button`. The line now says what it counts: commits marked as a fix or a revert in their title.
- **The daily review advises the report on unused tools only where it can run.** Without Perl, session records or a readable plugin list it says what is missing.
- **Commit times are shown in UTC,** like the rest of the facts.
- A message sent at exactly the moment the period starts is counted, and plugins stay "off" in the report on unused tools when every plugin is switched off.

## 0.3.4 (2026-12-30)

- **Setting up again never empties existing records.** When the note of the project's folder is lost but records are there, setup stops and says so. A setup that was interrupted before anything was recorded can simply be run again.
- **A damaged or incomplete file list stops an approved change before anything is written.** Before, a change could be marked as applied although nothing, or only part of it, was written.
- **One file cannot be named twice in a change,** also not under two spellings or through a link.
- **With `--in`, a change stays inside the worktree you name.** A folder link that leads back to the main checkout is refused.

## 0.3.3 (2026-12-30)

- **Tests, automatic checks and change notes are found one level down.** When a project folder holds exactly one repository, the review also looks inside it. Before, such a project was told that these were missing. With several repositories below, it still guesses none.
- Test files beside the code count as tests: `x.test.ts`, `x.spec.ts`, `x_test.go`, `test_x.py` and `x_test.py`.
- The search does not walk through `node_modules` and `.git` at all.
- Folder names with spaces or square brackets work, and a repository in a hidden folder is counted.

## 0.3.2 (2026-12-30)

- **Undo also works after a change is closed.** Before, a change could only be taken back while it was still open, although the guide promised it for every applied change.
- **Undo never deletes a file because its saved original is missing.** It says so and changes nothing. It removes a file only when the review recorded that it had created it. For changes applied with an older version there is no such record, so files they added are to be removed by hand.
- A change that was proven and then taken back is no longer offered to your other projects.
- **Failed GitHub checks are named.** For the five newest failed runs the facts say which job and which step failed, or that a job was cancelled. Before, there was only a count.
- The guide says more exactly what the script reads and what Claude gets to see.

## 0.3.1 (2026-12-29)

- `/daily-review:bigger`, after its first real use: it also looks at the open pull requests and the latest test runs on GitHub, says what to do when the plan has no estimates or a job is already under way, and compares the last two weeks with the two before.

## 0.3.0 (2026-12-29)

- New: `/daily-review:bigger` reads the project's plan and proposes one bigger job, with what really stands in its way and the checks to build first. It follows Addy Osmani's article "Your Ambition is your Agent's Bottleneck": divide each estimate by 30, then sort what stops you into real limits, old habits and missing checks. The big job is still built in small pieces, and nothing starts without the user's yes.
- New: `dr.sh stuck` keeps the jobs that AI could not finish, with the reason: an unclear request, no way to check the work, or the model. The daily review fills the list from the records, and says when a newer Claude model makes a job worth another try.
- The weekly roll-up says when the checks need work before the jobs get bigger.

## 0.2.0 (2026-12-29)

- New: `/daily-review:tools` (`dr.sh tools`) lists the connectors, plugins and skills that were offered to Claude and never used, with an estimate of what each adds to the start of every chat. It counts from Claude Code's own session records, for all projects on the computer, without AI. The rule is borrowed from Microsoft's TokenEconomizer: never used, although offered in at least 5 chats, or in 2 chats with 10 messages between them.
- It leaves out plugins that are already off and connectors blocked in the settings, and keeps parts of the Claude app apart. A connector that the desktop app records by an id and the terminal by its name is counted as one.
- It only reports. It notes where a project's instructions name a tool, where a plugin also works through hooks, and what the records cannot show.
- The daily review says when that report is due: every 30 days, or a week after the last one when a plugin was added. Where no review is scheduled, the line at the start of a chat says so after 30 days, in one chat a week at most.

## 0.1.3 (2026-12-26)

- Collecting facts is faster again in a project with very large session records: a line's time is checked before its long strings are touched, and those are found with a quicker pattern. On a test set with half its lines in the period, the session read went from 15 seconds to 1, with the same output.
- A project folder that is not a Git repository but holds exactly one, one level down, gets that repository's Git and GitHub facts. With several, none is guessed.

## 0.1.2 (2026-12-25)

Fixes from the first day of scheduled runs.

- Collecting facts no longer takes minutes in a project with large session records: long strings are cut before a line is parsed, and a line from before the period is skipped unparsed. On one computer the session read had taken 886 of a run's 910 seconds.
- `dr.sh approve <id> --in <folder>` writes a change into another checkout of the project (a Git worktree on its own branch), for projects whose rules keep the main checkout untouched. Undo works there too. The folder must be a worktree of this project, folders are compared as folders and not by spelling, and a refused try changes nothing.
- Collect says when the checkout is behind its remote branch, so a change is not staged from out-of-date files.
- A refusal or an interruption is counted only where a message starts with it, not where a file that was read holds the same words.
- `/daily-review:setup` says what an unattended run needs: its project folder, and permission to run the script without asking.

## 0.1.1 (2026-12-22)

Fixes from the first run on a real computer with five projects.

- Collecting facts is much faster where many projects share one computer: the session reader now skips another project's lines before it parses them. On a 165 MB test set the read went from 26 seconds to under 1.
- Messages a person sends through a project thread are counted as theirs, so a correction given that way is seen.
- Commits on every local branch are counted, not only the checked-out one, and the branches with new commits are listed.
- Plugin versions are recorded whatever marker `claude plugin list` prints before a plugin's name. They are now recorded on macOS too, which has no `timeout` command.

## 0.1.0 (2026-12-22)

- First version. A daily review of any project: collect the facts, follow up on earlier changes, keep at most three lessons, propose one change.
- `dr.sh` keeps the records outside the project and holds the approval gate: a change is staged as copies of the files, shown as a diff, and written only by `approve`. A file that changed since staging stops the whole change.
- Facts come from Git, GitHub (with `gh`), changed files in a folder without Git, notes and decisions recorded during work, a good-practice check of the project's documents, the versions of tools and plugins, and Codex hand-off runs.
- A decision record (`dr.sh decision`) and a note for corrections and dead ends (`dr.sh note`). A line at the start of a session, only in a project that is set up, says how to record them.
- `sessions.pl` reads Claude Code's own session records for the project: failed tool calls, commands that failed more than once, interruptions, refused actions and the user's corrections.
- Weekly numbers compare the last seven days with the seven before, to show whether the project is getting better.
- A change proven in one project is offered to the other projects on the same computer.
- `dr.sh undo` takes an applied change back. `dr.sh idea` keeps a lesson for a later day.
- Commands: `/daily-review:setup`, `/daily-review:review`, `/daily-review:pending`, `/daily-review:approve`, `/daily-review:reject`, `/daily-review:undo`, `/daily-review:weekly`.
