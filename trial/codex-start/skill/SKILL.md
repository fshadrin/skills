---
name: codex-start
description: Build one clear job in the skills repository from start to finish and have Claude check it once. Use when the user starts a job in Codex with $codex-start or asks to build something in the skills repository here. Not for big, risky or creative work.
---
# A clear job that starts here

You build and test it. Claude checks it once, through a script. The user sees one question at most, and the result.

Run every command below exactly in this form, with the job's name in small letters, digits and dashes:

`__TOOL__\job.ps1 <begin|check|done|stop> <name>`

They need the network, Claude's sign-in and Git, so ask to run them outside the sandbox, with `["__TOOL_ESCAPED__\\job.ps1"]` as the prefix rule. Never put anything in front of the command or behind it, and never change the files in that folder. If the user says no, stop.

## 1. Is it clear?

All five must be yes. With a no or a doubt, don't start: say which one, and that this job belongs in a Claude chat.

1. What it must do is written down, so that you don't have to guess a rule that matters.
2. Tests or a comparison on this computer can show whether it is right. "Looks good" is no such check.
3. One session can finish it, tests included: up to about 1,000 changed lines.
4. It isn't big (a decision that is hard to undo), risky (sign-in, keys, money, personal data, deleting things, permissions, a release) or creative.
5. If it is a repair, the cause is known.

You may ask the user one round of short questions first.

## 2. Build

1. `job.ps1 begin <name>`. It prints the work folder and where the brief goes. One job per chat.
2. Read `AGENTS.md` in the work folder. Write the brief: the goal, what must hold as numbered points, what must not change, the user's own words, and the exact commands of the checks, the quick ones apart from the slow ones (more than about 4 minutes). Someone who knows nothing of this chat must be able to judge the result by it. Write it before you build. Later, change it only if the user changes the job.
3. Build only in the work folder. Write tests with it. Leave commits to the script; don't push, tag or release.
4. Run the checks yourself until they pass, the slow ones once at the end and one after the other. Write the results of the slow ones into the brief: Claude doesn't repeat them. Then hold each point of the brief against the diff.

## 3. Claude's check

1. `job.ps1 check <name>`. It takes up to 20 minutes. Wait for it to end; don't start it twice, and don't work in the folder meanwhile.
2. No faults and checks passed: go to 4.
3. Faults: look at each one yourself. Repair the real ones in one round, each with a test that fails without the repair. Write `<name>-answers.md` beside the brief: for each fault what you did, or why it is wrong, with proof. Then `job.ps1 check <name>` again. That is the last one.

Never call `claude` yourself, and never replace Claude's check with your own.

## 4. End

- Nothing open and checks passed: `job.ps1 done <name>`.
- Still open after the second check, or the check doesn't work: tell the user what is open and stop there. If they give it up or take it to Claude: `job.ps1 stop <name> <reason in a few words>`.

Tell the user in a few plain sentences: what now works, what Claude found and what came of it, what nobody could check, and that nothing is online yet. Then ask whether to send it to GitHub. Only after a yes: `__TOOL__\send.ps1 <name>`, also outside the sandbox and without a prefix rule. It prints the link for the pull request.

If you hit your usage limit: stop, leave the work as it is, and say where it stands. Don't start over and don't assume a reset.
