# daily-review

A daily review that makes any project, and the setup around it, a little better each day.

Once a day Claude reviews what happened and saves lessons and decisions without asking. It proposes up to **one change** a day and applies it only if you say yes.

It works in any folder: a code repository, a folder of documents, with or without Git.

## Why

Most lessons are lost when a session ends. The same mistake comes back a week later, the README drifts away from the code, and nobody remembers why a decision was made. A review that runs every day, works from records and always follows up on its own changes fixes that in small steps.

## What a day looks like

1. **Collect.** A script gathers the facts since the last review. No AI runs in this step.
2. **Follow up.** Changes applied earlier are checked first: are they really in effect?
3. **Learn.** Four questions against the facts: what was meant to happen, what happened, why the difference, what should change. At most three lessons are kept.
4. **Propose.** If a change is worth making, Claude stages it for you to review. It chooses the most lasting form that fits:

   | Form | Example |
   | --- | --- |
   | A check | A test or CI step that fails when the mistake comes back |
   | A default | A setting or a tool version, in the project or in your setup |
   | A skill | A way of working that was hard to find and will be needed again |
   | A rule | One line in `AGENTS.md` or `CLAUDE.md` |

5. **Report.** Under 100 words, with one question: approve or reject.

A quiet day gets one line.

## What it reads

| Source | When |
| --- | --- |
| Commits, changed files, reverts and fixes | The folder is a Git repository |
| Files changed since the last review | The folder has no Git |
| Merged pull requests and failed CI runs | The repository is on GitHub and the `gh` tool is signed in |
| Claude Code's own session records: commands that failed more than once, interruptions, actions you refused, and what you said when you corrected Claude | Claude Code keeps records on this computer (it does by default) and Perl is installed |
| Notes and decisions recorded during work | Always |
| Ideas kept from earlier days, and changes proven in your other projects | Always |
| Good practice: README, instructions for AI sessions, change notes, tests, automatic checks, and how far each document lags behind the work | Always |
| Tool and plugin versions, and what changed in them | Always |
| Codex runs | [codex-handoff](../codex-handoff/README.md) is used on this computer |

## Does it work? The weekly numbers

`/daily-review:weekly` compares the last seven days with the seven before:

- the share of fixes and reverts among commits
- failed CI runs
- failed tool calls in sessions
- how often you had to stop or correct Claude
- basic documents that are missing

If the numbers do not improve, the roll-up says so.

## Tools nobody uses

Every connector, plugin and skill that is switched on adds text to the start of every chat, used or not. `/daily-review:tools` reads the session records of all your projects and lists:

- what was **never used**, although it was offered in at least 5 chats, or in 2 chats with 10 messages between them
- what is used in one project and not in another
- what is in use, how often, and when last
- about how many tokens each one adds to the start of a chat (an estimate from the length of its text)

It switches nothing off. The daily review says when this report is due: once a month, or a week after the last one when a plugin was added. Without a scheduled review, Claude mentions the monthly one in a chat. The rule is borrowed from Microsoft's TokenEconomizer.

## Bigger jobs

Agents that only get small jobs never show what else they can do. `/daily-review:bigger` reads your plan and proposes **one** bigger job on a single page:

- what a small new team would build for the same people, and what it would leave out
- each estimate divided by 30, not as a promise but to show what really takes the time: a real limit, an old habit, or a missing check
- the checks to build first, and the first piece you could open

The job is big, but its pieces stay small. Nothing starts without your yes. The method and the questions come from Addy Osmani's article [Your Ambition is your Agent's Bottleneck](https://x.com/addyosmani/status/2128026328871952420). The article gives no measured case for the "10x" and "100x" it speaks of, so the plugin promises none.

The daily review also keeps a list of **jobs AI could not finish**, each with a reason: the request was unclear, nothing could check the work, or the model was not able to. When a newer Claude model is in use, or the missing check exists, it names one that is worth another try.

## Lessons travel between projects

When a change is proven in one project, it is offered to your other projects on the same computer at their next review. Each project still decides for itself, and you still approve.

## Decisions and notes

During normal work, Claude records two things in one line each, at the moment they happen:

- a **decision**, with its reason
- a **note**, when you correct its approach or it finds the working way after a dead end

The next review learns from these. Decisions are also listed in the weekly roll-up, and the review proposes adding them to the project's own decisions document.

## Install

**On Windows, install Git Bash before setup.** It comes with Git for Windows. Without Git Bash, the plugin can't show a message.

In Claude Code:

```
/plugin marketplace add fshadrin/skills
/plugin install daily-review@fshadrin-skills
```

Then, in each project you want reviewed:

```
/daily-review:setup
```

It sets the project up and offers a daily schedule.

## Commands

| Command | What it does |
| --- | --- |
| `/daily-review:setup` | Set this project up and offer a daily schedule |
| `/daily-review:review` | Run today's review now |
| `/daily-review:pending` | Show the changes that wait for your answer |
| `/daily-review:approve` | Apply a proposed change |
| `/daily-review:reject` | Drop a proposed change |
| `/daily-review:undo` | Restore files or record a manual undo |
| `/daily-review:weekly` | The last seven days in numbers, with what repeated |
| `/daily-review:bigger` | Propose one bigger job for this project, and the checks it needs first |
| `/daily-review:tools` | Connectors, plugins and skills that no chat used, and what they cost |

You can also just answer in words: "yes, apply it", "no", "show me the diff".

## Safety

- **Only proposals need your yes.** The review saves its own records automatically. It writes the proposed files only after you approve. A scheduled run never approves.
- **Check the paths.** A proposal can name files outside the project, including settings shared with other projects. `--in` redirects only project files to another worktree. Outside files are written at their original paths.
- **One proposal a day by default.** Pending, open and rejected proposals staged today (UTC) count toward the limit. Closed proposals do not.
- **All destinations are checked first.** With `--in`, the script checks project files in the chosen worktree. If any destination differs from what the script saw at staging, none are written. If all pass, the script writes one file at a time. If a write fails, earlier writes stay in place. The error names the failed file and tells you to check the earlier ones.
- **Undo can restore files even after a change is closed.** Files must still match what daily-review wrote, and saved copies must be intact. Undo removes a file only if daily-review recorded that it created it. Undo older file additions by hand. If the proposal named no files, undo the work by hand too.
- **Treat the records as private.** The facts Claude reads can include unredacted parts of commands, error messages and your messages. Proposals keep full copies of the files they change, including settings files.
- **The script reads sessions locally.** It can also query GitHub. Codex run totals and the unused-tools report cover all projects on this computer.
- **Nothing is committed for you.** You decide when to commit.
- **Dropping a change does not undo it.** A review marks a change `done` with proof or `dropped` if it gives up or finds no proof after seven days.

## Where things are kept

Records stay on this computer in `~/daily-review/<project>` by default. If you set `DAILY_REVIEW_HOME`, choose a local folder outside every repository.

```
~/daily-review/<project>/
  facts/<date>.md     the collected facts of each review
  pending/<id>/       proposed changes that wait for you
  open/<id>/          applied, not yet proven
  closed/<id>/        proven, dropped or undone
  rejected/<id>/      rejected by you
  lessons.md          one line per lesson
  decisions.md        one line per decision, with its reason
  notes.md            corrections and dead ends recorded during work
  ideas.md            lessons that wait for their turn
  stuck.md            jobs AI could not finish, with the reason
  history.csv         every review and every change, for the weekly numbers
  metrics.csv         one line of numbers per review, for the weekly comparison
~/daily-review/_shared/proven.md         changes proven in any project
~/daily-review/_shared/tools-<date>.md   the reports on unused tools
```

Two projects whose folders have the same name need `DAILY_REVIEW_PROJECT` set to a different name for one of them.

## Limits

- A scheduled task on your computer runs only while the Claude desktop app is open and the computer is awake. A missed run is caught up once.
- Claude Code may ask for permission to write outside the project on the first run. This can stop an unattended review.
- The plugin cannot create the schedule by itself: Claude Code plugins cannot ship one. `/daily-review:setup` creates it with you.
- It does not measure what a review costs in Claude usage.
- How well a review reads a folder of non-code work has had little testing.
- The report on unused tools sees what the session records show. It cannot count the use of a plugin that works only through hooks, and Claude Code may have deleted old records.
- Deleting a file cannot be staged yet. Such a change is proposed as kind `other` and done by hand after your yes.

## Requirements

Claude Code and Bash. Perl, which comes with Git Bash and macOS, is needed to read the session records. Git and the `gh` tool are optional and add more facts.

MIT licensed. See [LICENSE](../../LICENSE).
