# Changes

What changed in each version of daily-review, newest first. Dates are the day the version reached `main` (UTC).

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
