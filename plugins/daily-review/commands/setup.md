---
description: Set this project up for a daily review and offer a daily schedule
---

1. Run this in Bash (Git Bash on Windows) from the project's folder and show the output:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" init
```

2. Say in two sentences what happens now: a review once a day reads what happened, keeps lessons and decisions, and proposes one change, which is applied only after the user's yes. Records are kept in the folder the script printed, outside the project.

3. Offer the daily schedule and ask for a time of day. Then:
   - If this session has a tool that creates scheduled tasks, create one: daily at that time, on this computer, in this project's folder, with the instructions `/daily-review:review`. Tell the user what was created and where to see it.
   - If not, give the steps for the Claude desktop app: Code tab, Scheduled, New task, turn on "Only on this computer", pick this folder, schedule Daily, instructions `/daily-review:review`.
   - Say the two limits plainly: a task on the computer runs only while the app is open and the computer is awake, and a run that is missed is caught up once.

4. Offer to run the first review now with `/daily-review:review`.

Change nothing else. Do not set up other projects from here: each project is set up from its own folder.
