---
description: Set this project up for a daily review and offer a daily schedule
---

1. On Windows, install Git Bash before setup. Without it, the plugin can't show a message. Run this in Bash from the project's folder and show the output:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" init
```

2. Tell the user the review saves records without asking in the local folder shown above. If they set `DAILY_REVIEW_HOME`, choose a folder outside every repository. The review proposes up to one change a day and applies it only after their yes.

3. Offer the daily schedule and ask for a time of day. Then:
   - If this session has a tool that creates scheduled tasks, create one: daily at that time, on this computer, in this project's folder, with the instructions `/daily-review:review`. Tell the user what was created and where to see it.
   - If not, give the steps for the Claude desktop app: Code tab, Scheduled, New task, turn on "Only on this computer", pick this folder, schedule Daily, instructions `/daily-review:review`.
   - An unattended run stops at the first thing it must ask about, and nobody is there to answer. So make sure each task starts in its own project's folder (name the folder in the instructions if the tool has no folder setting), and that it may run `dr.sh` without asking: set the task's permission mode if the tool has one, or have the user press "Run now" once and allow the command for later runs. Offer to run the task once now, and tell the user plainly if you could not see a run finish.
   - Say the two limits plainly: a task on the computer runs only while the app is open and the computer is awake, and a run that is missed is caught up once.

4. Offer to run the first review now with `/daily-review:review`.

Change nothing else. Do not set up other projects from here: each project is set up from its own folder.
