---
description: Apply a proposed change (give its id, or leave it out when only one waits)
argument-hint: "[id]"
---

The user approves a staged change: $ARGUMENTS

If no id is given and exactly one change waits (`dr.sh pending`), use that one. If several wait, ask which.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" approve <id>
```

Say which files were written. Commit nothing unless the user asks. If the script refuses because a file changed since staging, reject the change, stage it again from the current file and show the new diff.

If the project's rules keep its main checkout untouched, follow the skill: make a worktree on a new branch and add `--in <that folder>`.
