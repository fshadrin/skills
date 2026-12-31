---
description: Take an applied change back (give its id and why)
argument-hint: "[id] [why]"
---

The user wants an applied change taken back: $ARGUMENTS

If no id is given and exactly one change is applied and not yet proven (`dr.sh status`), use that one. If several are, ask which.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" undo <id> "<why>"
```

Closing a change as `dropped` does not undo it. If the proposal named no files, the script only records the undo. Undo the work by hand with the user.

For files, report what the script restored or removed. It commits nothing. If a file has changed since approval, point to the saved original if there is one. Restore it by hand only on the user's word.
