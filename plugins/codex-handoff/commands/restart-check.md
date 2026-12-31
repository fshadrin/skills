---
description: Check whether a Codex run is in progress before restarting the computer or Claude, and list what to tell each session afterwards
argument-hint: "[hours to look back, 12 if left out]"
---

The user wants to know whether it is safe to restart: $ARGUMENTS

Run this in Bash (Git Bash on Windows), with the number of hours added only if the user gave one. Show the user its output first, word for word, in a code block:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" restart-check
```

Then say in one or two plain sentences whether to restart now or how long to wait. Tell the user the check covers handoff runs and visible `codex exec` processes but can't see active chats in the Codex desktop app. Mention any work a restart would interrupt in this session (a test, a server, an unsaved change, a step half done). Claim nothing about other sessions' work.

Start, stop and change nothing from this command: no Codex run, no `cx.sh resume`, no ending of a process, and no restart.
