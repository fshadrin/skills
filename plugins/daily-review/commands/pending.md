---
description: Show the proposed changes that wait for your yes or no
---

Run this in Bash (Git Bash on Windows) and show the user its output:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" status
```

For each change that waits, run `dr.sh diff <id>` and summarize it in two sentences: what it changes and why. Then ask which to approve and which to reject. Approve or reject nothing until the user answers.
