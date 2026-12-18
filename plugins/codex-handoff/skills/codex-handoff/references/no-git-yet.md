# A folder with no Git commit yet

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

**A folder with no Git commit yet** (check with `git -C "$P" rev-parse --verify HEAD`):
   - **For a `read` run** (a second opinion, a plan, a document to review), the project doesn't need a repo. Make only a new run folder, `$H/runs/<project>-<task>` (with `H` set as in step 2 of `SKILL.md`) (pick another task name if it exists, since it may hold another project's files), put the brief and copies of the files it needs in it, and pass the run folder as the work folder too. If that is the whole task, skip the worktree.
   - **Before the first `build`,** tell the user in plain words that Git keeps a history so changes can be undone, and ask for their OK to set it up. Run `git init` if the folder isn't a repo. If `git config user.name` or `user.email` is empty, ask what name and email to record, mention that they become visible if the project is ever published, and set them for this project only. Look for secrets before adding files. Then commit the existing files, or use `git commit --allow-empty -m "Start"` in an empty folder. Then go on to the worktree in step 2 of `SKILL.md`, like any other project.
