---
description: Show Codex's usage, its current step and whether Codex is stopped
---

Run this in Bash (Git Bash on Windows). Show the user its output first, word for word, in a code block:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" limits
```

Then say in one or two plain sentences what the step means for the work in this session, using "1. Check limits" in the codex-handoff skill. Start no Codex run, and never run `cx.sh resume` from this command.
