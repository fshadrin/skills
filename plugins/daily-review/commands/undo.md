---
description: Take an applied change back (give its id and why)
argument-hint: "[id] [why]"
---

The user wants an applied change taken back: $ARGUMENTS

If no id is given and exactly one change is applied and not yet proven (`dr.sh status`), use that one. If several are, ask which.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" undo <id> "<why>"
```

It puts the files back as they were before the change and commits nothing. If the script refuses because a file was edited after the change, show the user where the earlier version is kept and restore it by hand only on their word.
