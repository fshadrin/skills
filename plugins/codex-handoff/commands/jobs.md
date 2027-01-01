---
description: Show the job list that Codex works through on its own, look at its results, or turn it on for a project
argument-hint: "[status | results | on | add | schedule | off, or your own words]"
---

The user asks about the job list: written jobs that Codex builds, checks, reviews and repairs while no Claude is running. $ARGUMENTS

First read `${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/references/job-list.md`. Then run this in Bash (Git Bash on Windows) and show the user its first line, and the rest if it is short:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/jobs.sh" status
```

With no words from the user, or `status`, explain in one or two plain sentences what it does, what it waits for and what the user can do next. `queue empty` with no project listed means that the list is off. Say what it is for in two sentences and offer to turn it on for this project.

For anything else follow the reference file. Turning it on, making a schedule and resuming after Codex's limit each need the user's clear yes. Don't start jobs, mark results or clean up unless the user asked for that.
