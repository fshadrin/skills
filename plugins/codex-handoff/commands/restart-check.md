---
description: Look for Codex runs a restart of the computer or Claude could interrupt and list what to tell each session afterwards
argument-hint: "[hours to look back, 12 if left out]"
---

The user wants to check for active Codex runs before restarting. $ARGUMENTS

Run this in Bash (Git Bash on Windows), with the number of hours added only if the user gave one. Show the user its output first, word for word, in a code block:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" restart-check
```

Then explain the result in one or two plain sentences. For `WAIT`, say how long to wait if known. Otherwise, explain that the scan of handoff runs and visible `codex exec` processes can miss work, especially if it couldn't list processes. Ask the user to check the Codex app and other terminals before restarting. Mention any work a restart would interrupt in this session (a test, a server, an unsaved change, a step half done). Claim nothing about other sessions' work.

Start, stop and change nothing from this command: no Codex run, no `cx.sh resume`, no ending of a process, and no restart.
