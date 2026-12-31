---
description: Apply a proposed change (give its id, or leave it out when only one waits)
argument-hint: "[id]"
---

The user approves a staged change: $ARGUMENTS

If no id is given and exactly one change waits (`dr.sh pending`), use that one. If several wait, ask which. Confirm the user's yes covers any files outside the project, such as shared settings.

If the project's rules keep its main checkout untouched, follow the skill. Make a worktree on a new branch and add `--in <that folder>`. This redirects only project files. Outside files are written at their original paths.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" approve <id>
```

Say which files were written. Commit only if asked. If the proposal named no files, approval only records the yes. Do the work by hand with the user.

With `--in`, the script checks project files in the chosen worktree. If any destination differs from what the script saw at staging, it applies nothing. Reject the stale proposal. Staging it again counts as a new proposal. Today's proposals still count toward the daily limit after rejection. If blocked, wait until the next UTC day unless the user asks for another today (`DAILY_REVIEW_MORE=1`). Stage from the current files, show the new diff and ask again.

After the checks, the script writes one file at a time. If a write fails, earlier writes stay in place. Show the error naming the failed file and check the paths listed as `written:` before it.
