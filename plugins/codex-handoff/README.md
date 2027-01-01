<p align="center"><img src="assets/hero.jpg" alt="codex-handoff" width="100%"></p>

<h3 align="center">Claude briefs. Codex builds. Claude checks the work.</h3>

<p align="center">English · <a href="i18n/README.ko.md">한국어</a> · <a href="i18n/README.ru.md">Русский</a></p>

codex-handoff is a Claude Code skill that puts Claude and OpenAI's Codex on the same job. You talk to Claude. It hands the big work to Codex, tests what comes back, and asks for a second opinion before you commit to something you can't easily undo.

## Install

In the Claude app on your computer, open the **Code** tab, choose **Local**, and paste this:

```
Read https://raw.githubusercontent.com/fshadrin/skills/main/plugins/codex-handoff/SETUP.md and set up codex-handoff for me.
```

Claude asks before installing anything. You need a paid Claude plan and ChatGPT Plus or higher. If Claude can only copy the skill, you can still hand work to Codex. The control panel, live activity display, commands and stop reminders require the full plugin.

On Windows and Linux, [automated checks](https://github.com/fshadrin/skills/actions/workflows/test.yml) verify that setup reports `Codex is not signed in` after installation and test the script with a simulated Codex. The same checks run [on a Mac](https://github.com/fshadrin/skills/actions/workflows/mac-test.yml) when GitHub has one available.

<details>
<summary><b>Prefer the terminal?</b></summary>

With Git and the [Codex CLI](https://learn.chatgpt.com/docs/codex/cli) installed and signed in with ChatGPT, run these in Claude Code. They install straight from this repo, not from the Claude plugin store.

```
/plugin marketplace add fshadrin/skills
/plugin install codex-handoff@fshadrin-skills
```

</details>

## Why two models

A model that checks its own work tends to miss its own mistakes. This repo is an example. Claude prepared it for release and its 22 tests all passed. Then Codex read it and said **STOP**, with six blocking problems. Three of them:

| Claude's version | What Codex found |
|---|---|
| Said "ready" when Git was present | On a new Mac, Git can be present and still not work |
| Said "ready" when Codex was signed in | A sign-in with an API key is billed per use |
| Ignored upper and lower case in folder names | On some systems those are two different folders |

## How it works

<p align="center"><img src="assets/relay-en.jpg" alt="Claude writes the brief, Codex builds, Claude checks, a fresh Codex reviews, and Claude hands you the result" width="100%"></p>

1. **Brief.** Claude writes down the goal, the limits and the checks that prove it's done.
2. **Build.** Codex works in its own Git worktree, so your files stay as they are.
3. **Check.** Claude reads the changes, runs the tests and tries the result.
4. **Review.** In most modes, a fresh session that didn't build it reviews it too.
5. **Fix.** Problems go back to the builder, and the fix gets checked again.

You see the result and Codex's full answer. Small, safe edits skip all this: Claude just makes them.

For a big decision, each model writes its own proposal before it sees the other's, and nothing gets built until both agree or you decide. When creative work needs a direction, both make options and judge them without knowing who made which.

## Use it

Claude picks the skill up by itself when a job is big enough, in any project. Codex then reads that project's files, which go to OpenAI. To be sure it's used, name it:

```
Use codex-handoff to add CSV export to the reports page.
```
```
Use codex-handoff to decide with Codex how we should store user data.
```
```
Use codex-handoff to make three directions for the home page.
```
```
Have Codex argue against this plan. What breaks first?
```

### Tell it your plans

The first time, Claude asks which Claude and ChatGPT plans you have and which one usually runs out first. It then suggests the modes that fit and saves your choice. Change it any time: `Codex runs out first now`.

- If ChatGPT runs out first, Codex plans and reviews, and Claude builds and tests.
- If Claude runs out first, Codex builds, and Claude briefs and checks.
- If both plans are large, both can build at the same time.
- It adapts to the Claude model you're on. On a smaller model, planning and reviewing move to Codex and to a fresh Claude on the model you chose for reviews (your strongest, unless you name another).
- It watches Codex's usage. When you're using it faster than the week allows and Codex is the plan you want to protect, building ordinary work moves to Claude, and Codex is kept for reviews, then only for big decisions and anything you put in Max quality. If Claude is the plan to protect, it asks you first. If the limit is reached, it stops, saves the work and asks you. If you'd rather not wait, say `when Codex is out, carry on with Claude`: ordinary work then continues with Claude alone and is marked as not reviewed by Codex, while big, risky and creative work, and anything you put in Max quality, still waits for you.
- `limits` can compare both weeks and estimate Codex's pace without counting on an early reset.

### Choose what to spend

| Say | What changes |
|---|---|
| `use Codex-first` | Codex plans and builds. The easiest on your Claude plan |
| `use Claude-first` | Claude plans and builds, which spares your ChatGPT plan |
| `use best value` | Less effort, one round of fixes, no extra reviewer on ordinary work when Claude runs on Opus or stronger |
| `use two lanes` | For two large plans. Claude and Codex build separate pieces at the same time, and the one that didn't build a piece reviews it. When Codex's week runs ahead of pace, it stops building and only reviews. A job with clear instructions that tests can check isn't split: Claude builds it and Codex reviews it once. To spare Claude, say `let Codex build the clear jobs`, and a fresh Claude checks them |
| `use max quality` | The most thinking, and reviews from both models |

Big, risky and creative work always gets max quality, unless you turn it off for that task.

### Choose who leads

| Say | What changes |
|---|---|
| `use planner mode` | Codex plans what isn't obvious and reviews. Claude builds and tests |
| `use supervisor mode` | Claude plans and builds. Codex reviews and can veto |
| `use lead mode` | Codex plans a longer project and builds it in batches. Claude checks each one |

If Claude runs out first and Codex has room, say `let Codex run ahead of pace up to 70%`. Codex then keeps building until 70% of its week is used, and only from there does it slow down.

### A second ChatGPT account

If you have a second ChatGPT account of your own, Codex can use it too. Say `set up my second ChatGPT account as backup`, or `use my second ChatGPT account first`. Claude creates a second Codex folder, you sign in to the second account there, and `plans.md` keeps the folder and which account comes first.

If one account hits its limit mid-task, Codex saves the work. If both accounts are out, Codex stops (exit 3). If the other account has room, Codex tries to continue there, in the same chat if possible. The run pauses (exit 4) if switching needs your OK, sign-in fails or less than five minutes remain. Runs return to your preferred account when available. The log shows which account each run used.

Know the risk first. OpenAI's Terms of Use tell users not to "circumvent any rate limits or restrictions", and OpenAI has not said whether a second paid account of your own counts. It can suspend accounts that break its terms. The ways OpenAI itself offers are extra credits, a larger plan, or an API key. This is off unless you turn it on, and never use someone else's account.

### A job list for when you're away

With several clear jobs, you can write them down and let Codex work through them while no Claude is running. Say `turn on the job list for this project`. It is off until you do.

For each job, Codex builds on a branch of its own, your project's own test command runs, a fresh Codex chat reviews the work, and Codex repairs it up to two times. A research job gets a second chat that tries to prove the answer wrong. Nothing is pushed or merged, and your own files aren't touched. When you're back, say `look at the job list`. Claude checks the results, and you decide what to keep.

- **Limits:** a new job starts only while less than 70% of Codex's week is used. You can change that number. At Codex's limit the list stops and waits for you.
- **By itself:** with your OK, your computer's scheduler starts the list every 15 minutes. The computer must be on. Without a schedule, the list runs when you ask.
- **Side by side:** it starts with one job at a time. You can allow up to 12. Another one starts only while memory and processor have room.

Codex reviews Codex here, so look before you merge. On the first computer that used such a list, 25 of 26 reviewed builds had a fault in the first review, and 16 still had one after one repair. Keep big decisions, risky changes and design out of it. We expect it to save Claude usage, but haven't measured that yet.

### The control panel

`/codex-panel` opens a panel beside the chat in Claude Code. It shows how much of Codex's limit is used and when it resets, your modes, what Codex is working on now, the latest runs, and the last seven days. Press a button to change a mode, for this chat or for every project. If you have a second ChatGPT account, you choose there which one runs use first. If Codex is stopped, that is where you let it run again. The panel speaks English and Korean, with a button to switch.

<p align="center"><img src="assets/panel-en.png" alt="The control panel, showing what Codex works on, usage, mode buttons and the latest runs" width="60%"></p>

You need Claude Code 2.1.286 or later. It draws in the terminal, in the Code tab of the Claude desktop app and in the VS Code extension. In other places, `/codex-panel` answers in text or isn't there; use the commands below. Opening it starts no Codex run and uses no tokens.

**Is Codex working right now?** A line above the message box in every local chat shows the project, job, time elapsed and number of helpers. It covers runs Claude started and chats in the Codex app on this computer. You may see the first words of a message you sent to Codex in another project. **Hide** removes the line from this chat. **Details** shows all jobs. The line flags ten minutes of inactivity and disappears when Codex finishes. The plugin checks local Codex files every 20 seconds. Cloud work doesn't appear.

### Commands and the stop guard

In Claude Code the plugin adds five commands: `/codex-handoff:limits` shows Codex's usage and whether it is stopped, `/codex-handoff:plans` shows or changes your saved plans, `/codex-handoff:mode` shows or switches the modes, `/codex-handoff:jobs` shows the job list, and `/codex-handoff:restart-check` lists runs a restart could interrupt and tasks to resume afterwards. The restart check looks at handoff runs and visible `codex exec` processes. It can miss active runs, especially if it can't list processes, and it can't see Claude's own work. Even if it finds nothing, check the Codex app and other terminals for work in progress before restarting.

While Codex is stopped at its limit, a plain `codex` command from Claude's shell is refused until you say it may run again. This is a reminder for a session that forgot, not a lock: a call by full path gets past it, and the script's own stop check still applies. When there is something to say, a session also opens with one line: that Codex is stopped, or how much of its limit was used after the last logged run. These need the plugin: a copied skill folder has neither the commands nor the reminders.

## What stays with you

- Deploying, deleting, buying anything for your project and changing the goal always need your OK.
- A new work folder starts from committed files. Setup doesn't check for secrets. When preparing a task, the skill stops on filenames like `.env`. It skips examples ending in `.example`, `.sample` or `.template` and never scans file contents for secrets. Keep real secrets out of work folders, briefs and run folders.
- Codex runs only through your ChatGPT sign-in. The script refuses API keys, which are billed per use. If you bought extra credits or turned on automatic top-up in ChatGPT, those can be spent without asking once your plan's allowance runs out.

Runs count toward both plans' limits. Briefs, answers and worktrees are kept in `codex-handoff` in your home folder. So are a log of every run, what each review found, and a short list of lessons for each project, which goes into later briefs so the same mistake isn't built twice. To keep them elsewhere, set the environment variable `CODEX_HANDOFF_HOME` to a full path, and `CODEX_HANDOFF_WORKTREES` too if the worktrees should go somewhere else again.

## Update

In the desktop app, paste the original setup message again.

If you installed the full plugin from a terminal, ask Claude Code to run both commands in order, then quit and reopen Claude.

```
claude plugin marketplace update fshadrin-skills
claude plugin update codex-handoff@fshadrin-skills
```

<sub>[MIT](../../LICENSE) · [Changes](CHANGELOG.md). A personal project, not made or endorsed by Anthropic or OpenAI.</sub>
