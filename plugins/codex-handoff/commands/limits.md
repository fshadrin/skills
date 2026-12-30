---
description: Show Codex's usage, its current step and whether Codex is stopped
---

Run this in Bash (Git Bash on Windows). Show the user its output first, word for word, in a code block:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" limits
```

The step line is worded for the lead mode saved in `plans.md`. If another lead mode applies here (named in this conversation, or the project's default), run it again with `CX_LEAD=<that mode>` in front of `bash` and show that output instead.

Then say in one or two plain sentences what the step means for the work in this session, using "1. Check limits" in the codex-handoff skill. If both weeks are short at step 1 or 2, Codex keeps the work needed now and the rest waits. Claude's line compares the saved percentage with time gone and says how old the reading is. Ignore it after 24 hours or its reset.

Explain any estimate as what would happen at the recent pace, up to the normal reset. The first mark is 70% or the user's `codex_run_to`, the second is 85%. A provider's promise can ease steps 1 and 2 until a new week shows up or the promise expires. Past early resets on this computer give no date for another one. Plan on the normal reset.

Start no Codex run, and never run `cx.sh resume` from this command.
