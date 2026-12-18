---
description: Show Codex's usage, its current step and whether Codex is stopped
---

Run this in Bash (Git Bash on Windows). Show the user its output first, word for word, in a code block:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" limits
```

The step line is worded for the lead mode saved in `plans.md`. If another lead mode applies here (named in this conversation, or the project's default), run it again with `CX_LEAD=<that mode>` in front of `bash` and show that output instead.

Then say in one or two plain sentences what the step means for the work in this session, using "1. Check limits" in the codex-handoff skill. Start no Codex run, and never run `cx.sh resume` from this command.
