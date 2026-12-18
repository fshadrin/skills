---
description: Show or change the saved Claude and ChatGPT plans and the modes chosen for them
argument-hint: "[what changed, for example: Codex runs out first now]"
---

Run this in Bash (Git Bash on Windows) and show the user what is saved:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" plans
```

If the user gave a change ($ARGUMENTS), or the script says `not set`, `incomplete` or `changed`, follow `references/choosing-plans.md` in the codex-handoff skill: ask only for what is missing, show the row of the table that fits, let the user choose, save `plans.md`, and run the script again to confirm `plans: ok`. Never state a plan's allowance or price from memory. Save `codex_out: carry-on` only when the user chose it in their own words.
