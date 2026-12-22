---
description: Drop a proposed change (give its id and, if you like, why)
argument-hint: "[id] [why]"
---

The user rejects a staged change: $ARGUMENTS

If no id is given and exactly one change waits (`dr.sh pending`), use that one. If several wait, ask which.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" reject <id> "<why>"
```

Nothing in the project changes. Do not propose the same change again unless new facts appear.
