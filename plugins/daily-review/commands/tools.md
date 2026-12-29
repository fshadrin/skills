---
description: Show which connectors, plugins and skills no chat on this computer used, and what they cost at the start of a chat
---

Run this in Bash (Git Bash on Windows). It reads every session record on this computer and can take minutes where these are many gigabytes, so give it a timeout of 10 minutes:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" tools
```

Then report it as the daily-review skill describes under "Unused tools". Switch nothing off: the user decides what goes.
