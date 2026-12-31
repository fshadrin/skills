---
name: daily-review
description: Use to review a project once a day and improve it - when the user asks for a daily review, a retrospective, "what did we learn", "improve this project", a weekly roll-up, which tools and plugins go unused, or what bigger thing the project could take on; when a scheduled task runs the review; when the user says yes or no to a proposed change; and, in a project where daily-review is set up, when the user corrects your approach, you find the working way after a dead end, or a decision is made, so that it gets recorded. Works in any folder, with or without Git, for code and for other work.
---

# Daily review

Once a day, review what happened and propose up to one change to the project or its setup. Save the review's own records without asking. Apply a proposal only with the user's approval.

Use `dr.sh` in this skill's folder to keep records and apply approved changes. Run it with Bash (Git Bash on Windows) from inside the project:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/daily-review/dr.sh" <command>
```

`dr.sh` with no command lists the commands. Records stay on this computer in `~/daily-review/<project>` by default. Run `dr.sh status` for the actual path. If you set `DAILY_REVIEW_HOME`, choose a local folder outside every repository.

## Rules that always hold

1. **You propose, the user decides.** `dr.sh approve` does not prompt. Run it only after the user says yes to that change in this conversation. A scheduled or unattended run never approves anything.
2. **Before approval, write only in daily-review's own folder.** Stage every change with `dr.sh propose` and edit the staged copies. Do not edit the project, a settings file or a skill directly as part of a review.
3. **One proposal a day by default.** Pending, open and rejected proposals staged today (UTC) count toward the limit. Closed proposals do not. Set `DAILY_REVIEW_MORE=1` only if the user asks for another.
4. **Work from records, not from memory.** Every lesson points at a fact in the collected facts, a note, or something the user said. If the records do not show it, do not claim it.
5. **Lessons, not logs.** A lesson is a general rule plus one clause of why. No story of the incident, no dates, no names, no pull request numbers.
6. **Mark a change done only with proof.** Closing it as `dropped` leaves the change in place.
7. **Check the scope.** Report lessons about other projects to the user. Flag any files outside this project, including shared settings, before asking for approval.
8. **Treat records as private.** Facts can include unredacted parts of commands, error messages and the user's messages. Proposals keep full copies of the files they change, including settings files. Keep secrets and personal details out of what you write.

## The daily review

Run the steps in order. Keep it short: read the collected facts, and open a file or a log only when a fact needs it.

1. **Collect.** `dr.sh collect`. If the project is not set up, run `dr.sh init` first. The output is everything the review needs: open changes, notes recorded during work, earlier lessons, ideas kept from earlier days, what was proven in other projects, what went wrong in Claude Code sessions (failed commands, interruptions, the user's corrections), Git and GitHub activity, good practice, Codex hand-off runs where they exist, and what changed in the tools and plugins.
2. **Check open changes first.** For each applied change that is not yet proven, look for the evidence its `change.md` names. Proven: `dr.sh close <id> done "<evidence>"`. Given up, or older than 7 days with no proof: `dr.sh close <id> dropped "<why>"`. If one is not in effect, that is today's first lesson.
3. **Ask four questions against the facts.** What was meant to happen? What happened? Why the difference? What should change?
4. **Keep at most three lessons.** Record each with `dr.sh lesson "<rule, and why>"`. Prefer a lesson that came up before (the facts list earlier lessons).
   **Look for a job that AI did not finish**: given up, cut down, taken over after repairs that failed, or stopped by the user. Keep it with `dr.sh stuck` and the likeliest reason: `unclear` (the request left something open), `no-check` (nothing could show whether it was right), or `model` (clear, checkable, and it still failed). Choose `model` only when the first two are ruled out, and add the id of the model that tried it, if the facts or that session's record show it; never guess it. When the facts say that the model has changed since, or the missing check now exists, name one such job in the report as worth another try, with the clearer request or the new check. The user decides, because a try costs usage.
5. **Choose one change** and decide its kind with the ladder below. Keep each lesson that deserves a change but did not get today's with `dr.sh idea "<text>"`. On a day with no new lesson, take the change from the ideas list, or from what was proven in another project when it applies here, and take the idea off with `dr.sh idea drop <number>`. If nothing is worth a change, propose none.
6. **Stage it.** `dr.sh propose <kind> "<title>" <file>...`, then fill in the staged `change.md` (why, what changes, how we will know it is in effect) and edit the staged copies of the files. Check it with `dr.sh diff <id>`.
7. **Record and report.** `dr.sh record <lessons kept> <id or none>`. Then report to the user in under 100 words: what happened in one sentence, the lessons, the proposed change with its id, and one question: approve or reject. A day with no activity gets one line and no change.

## The ladder: which kind of change

Take the highest rung that fits. A higher rung works without anyone having to remember it.

| Kind | What it is | Use when |
| --- | --- | --- |
| `check` | A test, a CI step, a hook or a script that fails when the mistake comes back | the mistake can be detected by a machine |
| `default` | A setting, a script default or a tool version, in the project or in the setup around it | the right behaviour can be made the automatic one |
| `skill` | A new skill, or a patch to one | a multi-step way of working was found that is worth repeating |
| `rule` | One line in the project's instructions (`AGENTS.md`, `CLAUDE.md`) or a document | nothing above fits and people or sessions need to know it |
| `other` | Something done by hand after approval | the change is not a file, such as installing a tool |

If no rung fits, drop the lesson. When a check now enforces something a rule line says, propose removing the rule line.

**A skill is proposed only when** one of these happened, and the lesson has shown up on two different days: a multi-step way of working was worked out that will be needed again; errors or dead ends came before the working way; the user corrected the approach. Patch an existing skill before creating a new one. Put a new project skill in `.claude/skills/<name>/SKILL.md` in the project (add `.agents/skills/<name>/SKILL.md` when the project is also worked on with Codex).

**What the sessions show is the strongest signal.** A command that failed more than once points at a missing default or a missing line in the instructions (the right command, the right tool). Something the user said after stopping or correcting Claude is a rule the project does not state yet: turn it into the highest rung that fits. Quote the user's words in `change.md` only as far as needed.

**The setup around the project counts too.** The facts show which tools and plugin versions changed, and what is missing. A change may target a file outside the project, such as a user settings file: name it by its full path in `dr.sh propose`. Say plainly in `change.md` that it affects more than this project.

## Good practice: documents and decisions

The facts have a section on good practice. Use it when choosing the change:

- **Missing** README or instructions for AI sessions (`AGENTS.md` or `CLAUDE.md`): propose a short first version, built from what the records show. This comes before finer lessons.
- **A document that lags** (many commits since it last changed, and the work touched what it describes): propose the update.
- **Decisions**: when a decision is made during work, record it at once with `dr.sh decision "<what>" "<why>"`. In the review, if the notes, commits or pull requests show a decision that was not recorded, record it. When the project has a decisions document (`docs/decisions.md` or similar), propose adding the new ones to it; when it has none and decisions keep coming, propose creating one.
- **No tests, no automatic checks, no Git**: say so once, as a proposed change when it is the most useful thing that day. Do not repeat it daily after a rejection.

## During ordinary work

In a project where daily-review is set up, a line at the start of the session says so. Then, as part of normal work and without making a point of it:

- The user corrects your approach, or you find the working way after a dead end: `dr.sh note "<what, and why>"`.
- A decision is made: `dr.sh decision "<what>" "<why>"`.

These one-line records are what the next review learns from.

## When the user answers

- Yes: read the project's rules first. If they require a branch or an untouched main checkout, make a worktree on a new branch from the current remote branch. Add `--in <that folder>` to `dr.sh approve <id>`. Only project files go there. Files outside the project are written at their original paths.
  - Run `dr.sh approve <id>` with the option above if needed. Report which files were written. If the proposal named no files, do the work by hand with the user. Commit or open a pull request only if asked and the project allows it.
  - With `--in`, the script checks project files in the chosen worktree. If any destination differs from what the script saw at staging, nothing is applied. Follow [the approval instructions](../../commands/approve.md) to stage it again and ask for a new yes.
  - If a write fails, earlier writes stay in place. Show the error and list the files to check.
- No: `dr.sh reject <id> "<why>"`. Do not propose the same change again unless new facts appear.
- "Take it back": `dr.sh undo <id> "<why>"` can restore unchanged files from intact copies. If the proposal named no files, it only records the undo. Take the work back by hand.
- "Show me": `dr.sh diff <id>`.

## The weekly roll-up

`dr.sh weekly` gives the numbers for the last seven days, with a comparison against the seven days before: the share of commits marked as a fix or a revert, confirmed CI failures (cancelled runs and runs that could not be checked stand apart), failed tool calls, and how often the user had to stop or correct Claude. Say plainly whether the project is getting better by these numbers, and do not explain away a number that got worse. Add, in under 150 words: whether more changes were closed than created, the lessons that repeated, rules that a check now makes unnecessary, and anything applied but still not proven. When fixes, or the times the user had to correct Claude, went up, say that the checks need work before the jobs get bigger. If the same lesson keeps repeating without a change that sticks, say so plainly.

## Bigger jobs

When the user asks what bigger thing the project could take on, or runs `/daily-review:bigger`, read `references/bigger-jobs.md` and follow it. It is not part of the daily review and is never run unasked.

## Unused tools

Every connector, plugin and skill that is switched on adds text to the start of every chat, used or not. `dr.sh tools` counts from the session records of all projects on this computer what was offered and what was used. When the collected facts say this report is due, run it once and add its result to the review's report. It is not the day's change, and needs none.

- **Report only.** Switch nothing off, remove nothing and edit no settings file because of this report. The user decides what goes, and where.
- **Not used is not the same as not needed.** Before you name something as a candidate, look for its name in the instructions and plans of the projects (the report has checked their `AGENTS.md` and `CLAUDE.md` only). Leave out what a coming job needs, and say why.
- Name the largest candidates first, with their estimated tokens, and call the numbers estimates. Do not list what is "too new to judge" or "cannot be judged" as unused.
- Parts of the Claude app and what is already off have lists of their own. They are not candidates.
- The desktop app records a connector of the account by an id. The report finds the name by itself where the terminal was offered the same tools. If an id is left, add the id, a space and the name on one line in `_shared/connector-names.txt` under `DAILY_REVIEW_HOME` (default `~/daily-review`). Keep that file on this computer.

## Setting up and scheduling

`/daily-review:setup` sets a project up and offers a daily schedule. The review runs once per project per day. On a computer with several projects, each project has its own records and its own schedule.
