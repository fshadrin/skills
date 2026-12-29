---
name: codex-handoff
description: Use when a coding task is big enough to hand to Codex (OpenAI's coding agent, running GPT 6.3), such as a feature, a multi-file change or a hard fix; when a decision is big or hard to undo and needs a second strong opinion; or when design, content, images or video deserve several creative options before one is picked. Also use when the user says which Claude or ChatGPT plan they have or which runs out first, or names a budget or lead mode (Codex-first, Claude-first, two lanes, max quality, best value, supervisor, planner, "use lead mode for X"), and for a second opinion when stuck, independent tests, fact checks and web research, blind judging, draft and critique, red team, skill and prompt review, and images or code-rendered video made by Codex. Always use for consequential decisions, risky changes and creative work, whatever the size of the edit, including changes to a character's voice or behaviour. Skip only routine, low-risk edits with one obvious answer.
---

# Codex hand-off

Claude runs the task: it writes the brief, verifies the work and talks to the user. Codex (OpenAI's coding agent, running GPT 6.3) is the builder or the reviewer, as the user's plans and modes decide, an equal thinking partner on big decisions, and the independent challenger. Both should ask whether the idea solves the user's real problem before anyone builds it.

**Who is who below:**

- **Claude** is this session: it coordinates, and builds where a mode says so.
- **Fresh Claude** is a Claude subagent that hasn't seen this conversation, started on `claude_model` from "Plans first": the model the user chose, or else the strongest Claude model their plan offers. It starts on that model whatever this session runs on, also when this session's model is stronger: the user chose it.
- **Codex** is the builder or thinking partner, in its own session.
- **Fresh Codex** is a new Codex session that didn't build or plan the work.

Where a step needs fresh Claude and that model can't be started, say so and stop before that step. Never swap in a weaker model silently: the user may approve another one for that task.

**Reference files.** This file is the core. Cases that don't come up in every job are in `references/`, in the folder this file is in. Where this file says to read one, read it before that step: it holds rules, not background.

Extra usage goes where it can change the outcome: competing ideas, testing the riskiest assumption, trying the real thing, independent review. It never goes on busywork: in a side-by-side test, long plans written for another model cost more and scored no better.

## Set up the job

If the project, the target or a key fact is missing from the request, ask one short question before any run.

Settle these in order, then do the work as **one** workflow. Tell the user the result in one line ("Max quality, Big: Codex and I each propose an approach, then Codex builds, about 5 Codex runs").

**Name the expected size in that line:** how many Codex runs the task should take, all of them counted (plan, plan checks, build, reviews, fixes). In Lead, name one for the mission plan with its checks, then one for each batch. When the task has used twice that number and isn't finished, start no further Codex run: tell the user what was spent (runs, and tokens from `runs-log.csv`), what is done and what is still open, and wait for their answer. If they say go on, name a new size. If the task itself changes, or work planned without Codex turns out to need it, name a new size before the next run and say why; never raise it only because the runs are used up. The limits on plan checks and fix rounds hold as well, whichever comes first.

1. **Project rules.** Read the project's AGENTS.md, whatever it points to for current authority, and the project's memory. **Project rules beat this skill.** Pull out who may build, review or judge, the required approvals and verdicts, the evidence to keep, and limits on subagents, engine calls, data, spending, pushes and merges. Add those gates to the workflow even where this skill asks for less, and copy the limits into the brief.
   - Use only the roles the project allows. Where it names Codex as the judge, one fresh Judge session does the review. Don't run a second one to stand in for a barred Claude reviewer.
   - If the rules forbid a hand-off the user just asked for, show them the exact rule and ask.
   - Look for unfinished work: an open worktree, a run folder without a result, the project's status record. Check whether a run is still going before touching it. Resume only what the project's rules and current assignment allow. If the new task depends on it, hold the new task until that work has passed its gates.
2. **Plans:** which subscriptions the user has, and which Claude model this session runs on (below). The modes are chosen from them.
3. **Level:** how much care this task needs (below).
4. **Budget mode:** what to spend (below). Big, risky and creative work is always Max quality.
5. **Lead mode:** who leads (below). It overrides the budget table on who plans, builds and writes tests, and in Supervisor and Planner on who reviews.

**Each planning, challenge and review step happens once.** When the project, a mode and the level all ask for the same step, do one run that satisfies the strictest of them.

**Resolve the roles once,** before any run: who plans, who builds, who writes the tests, who reviews, who fixes. Put the result in the one-line summary. Apply these in order. A later line never undoes an earlier one.

1. **Project rules** decide who may hold each role. Project limits cover every row below, including tests, fixes and fallbacks. If extra writers are barred, ask Codex for independent test cases in a `read` run where that is allowed, have the authorised builder add them, and let Claude try the result itself.
2. **Codex stopped.** While `cx.sh limits` says Codex is stopped, nothing below sends work to Codex ("Limit reached" in step 5).
3. **Max quality's gates** for big, risky and creative work: both models' own views, a `GO` from both on the final plan of a Big decision before building (or the user's own decision on the points still open after the second plan check), and both reviews. No mode, model or usage step removes them.
4. **What the user said in this conversation** about modes or who does what. It beats a saved project default, and a project default beats the user's own `plans.md`.
5. **This session's Claude model** ("Which Claude is running") decides which of Claude's roles the session does itself and which go to a subagent on `claude_model`.
6. **The saved lead and budget modes** fill every role still open. The lead mode decides who plans, builds and writes tests, and in Supervisor and Planner who reviews. The budget mode decides the rest.
7. **Codex's usage step** (step 1) then moves only roles the user did not name in this conversation. If it would change what they asked for today, ask.

If a role is left with no one who is both allowed and able to do it, stop there and tell the user which role is blocked and by which rule. Don't fill it with the next best worker. Small work is Claude's in every mode, unless a project rule bars Claude from it.

**If a project accepts work on an exact commit,** Claude commits first and the reviewer judges that commit. A real change afterwards needs a new verdict.

### Plans first

The modes spend two subscriptions, so they are chosen from what the user actually has. Run `bash "${CLAUDE_SKILL_DIR}/cx.sh" plans`. It needs neither Git nor Codex. In a cloud session, keep the same lines in the project's memory instead, and read and save them there.

- **`plans: ok`:** it prints the user's plans and the modes they chose for them. Use those without asking again. If it also prints `Add this line now: codex_reports: ...`, add that line to `plans.md`, so that a later change of plan is noticed.
- **`plans: not set`, `incomplete` or `changed`, or the user says their plans or modes changed:** read `references/choosing-plans.md` and follow it before the first job. It holds the question to ask, the table of what to recommend, and the lines of `plans.md`.
- **No one there to answer** (a scheduled or unattended run): use the project's saved default. Without one, use Codex-first with Auto, as versions before 1.4.0 did, and say in the report that the plans aren't set.

`tighter` names the plan every mode protects. Step 1's ladder follows it. **When Codex is the tighter plan, Claude builds in Max quality too** (it runs as Supervisor, or as Planner where that is the lead mode), unless the user named another lead mode for this work today: Codex keeps its own proposal, the plan check and the review, so its usage goes to the independent view and not to building. If the plans change, or the plan saved as the roomier one keeps running low, ask again and save the new answers.

### Which Claude is running

The split also follows the Claude model this session runs on, without being asked. Place the session by its model's class (its own system prompt names the model; if nothing does, ask, or in an unattended run treat it as mid-size), whatever the plan offers. Always name this session's model in the one-line summary, with what follows from it ("this session runs Sonnet, so Codex plans and a fresh Claude on Opus reviews"; "this session runs Fable, fresh Claude reviews on Opus").

"Opus or stronger" below means Opus and every model Anthropic places above it: Fable and Mythos, the tier above Opus, when this was written. A model this file doesn't name counts as Opus or stronger only where this session's own system prompt or the user places it there. Never guess a model's class from its name.

- **Opus, or a stronger model:** the session does everything the modes give it. Fresh Claude still starts on `claude_model`. If this session's model is stronger than `claude_model`, say so in the summary, so that the user can name the stronger model for reviews if they want it. Don't change `claude_model` yourself.
- **A mid-size model (Sonnet) or a small one (Haiku):** read `references/smaller-claude.md` before resolving the roles. In short: plans, hard diagnosis, reviews and Claude's side of Big, risky and creative decisions move to Codex or to a subagent on `claude_model`, and this session's own opinion never counts as one of the two views or as a review.
- **If the session's model changes during the work** (the user switches it, or a limit moves it), apply this again from that point and tell the user. Finished work and verdicts already given stand.

### Budget modes

**Big decisions, risky changes and creative work always run in Max quality,** whatever mode is the default, saved or named for the conversation. Only the user explicitly overriding Max quality for that exact task changes it; naming a mode is not enough, and an override never waives a safety rule, a required decision or an independent review. The mode they picked covers everything else. Reassess each batch: it goes back to that mode only when it carries out an agreed direction, brings no new Big decision, and is neither risky nor creative. Work that qualifies stays in Max quality through its checks and fixes.

- **Big** means a consequential choice that is expensive to reverse, sets the architecture or product direction, or commits a lot of future work. Several batches or several possible approaches are not enough on their own.
- **Risky** means a mistake could do real harm to security, permissions, privacy, money, data or availability: auth, payments, personal data, data loss, migrations and deploy setup always count.
- **Creative** means human taste decides how good it is, in anything people see, hear, read or experience, including the prompts and settings that shape it: portraits, character voices, dialogue, a new design, a brand, a story.

For the rest, the user picks a mode with a line such as "use max quality" or "Claude-first for this project". It lasts for that conversation. If they say "always", save it as the project's default in that project's memory; if they say "everywhere", save it in `plans.md`. A line that starts with `codex-handoff panel:` carries what the user pressed in the control panel (`/codex-panel`): treat it as their own words here. With nothing named, use the project's default, then the modes in `plans.md`, then **Codex-first**.

| | **Codex-first** | **Claude-first** | **Best value** | **Two lanes** | **Max quality** (always for big, risky and creative) |
|---|---|---|---|---|---|
| For | Spending Codex usage, sparing Claude's | Spending Claude usage, sparing Codex's | The most result per unit of usage | Two large plans: both build at once | The best result, whatever it uses |
| Plans | Codex, as part of the build | Claude | Codex, as part of the build | Whoever builds the piece | Big: "Decide together". Otherwise Codex, with Claude's challenge |
| Builds | Codex, including medium tasks | Claude | Codex | Both, each its own piece | Codex. Claude when Codex is the tighter plan |
| Research, diagnosis | Codex | Claude | Codex | Codex | Both when it matters |
| Tests for new logic | A fresh Codex session | A fresh Claude subagent | The builder; Claude adds the missing edge cases | The model that didn't build it | The model that didn't build it |
| Independent review | Fresh Codex | Fresh Claude | None beyond Claude's own check, when this session runs Opus or stronger | The model that didn't build it, fresh | Fresh Claude and fresh Codex |
| Creative options | | | | | Both make them, both judge blind |
| Fix rounds | Up to 3 | Up to 3 | 1 (`CX_ROUNDS=1`) | Up to 3; a stuck one goes to the other model | Up to 3 |
| Codex's effort | Script defaults; `medium` for simple lookups | Script defaults; `medium` for simple lookups | `medium` | `medium`; `high` for builds | `xhigh`; `max` for the hardest decision |

**Two lanes:** read `references/two-lanes.md` before the work is cut into pieces. It says which jobs are clear enough for Claude to build alone with one Codex review, what else goes to which model, how many pieces run at once, how Codex's pace opens and closes its lane, and when the other model takes over a repair. It needs the lead mode Auto.

**In every budget mode:** safety and project rules hold, and Claude reads the diff and runs the checks itself (step 6; for a clear job that Codex builds in Two lanes, a fresh Claude subagent does both). Risky changes always get an independent review. Choices that are hard to undo always need both models to agree, or the user's recorded decision. The fix-round limit is a hard stop (step 7).

### Lead modes

Set the same way ("use lead mode for this project"). With none named, use the project's default, then `plans.md`, then **Auto**.

| Mode | Claude | Codex |
|---|---|---|
| **Auto** (default) | Coordinates and verifies | As the budget mode says |
| **Supervisor** | Plans and builds everything itself, test files included | Reviews and can veto: the plan before any multi-file work, and every diff bigger than a small edit |
| **Planner** | Challenges Codex's plan once, builds everything itself, writes and runs the tests | Plans ordinary work whose approach isn't obvious, without building it, and reviews every diff bigger than a small edit |
| **Lead** | Checks the plan against the user's goal, verifies, tests, reports, commits | Plans the mission and builds most of it |

**Supervisor:** before multi-file work, Claude writes a short plan to `$R/agreed-plan.md` and gets a `plan-check` verdict (a `read` run that returns numbered findings, blocking ones first, and ends with `VERDICT: GO` or `VERDICT: STOP`). A real change to the plan afterwards needs a new verdict. **At most two plan checks per task** (`plan-check`, `plan-check-2`), the ones after a change included. If the second still says `STOP`, or the plan needs a third, no further check starts: Claude takes the open points to the user with both views. One exception, for this plan check only and never for a Big decision or a risky change, even where the user waived Max quality: when every open point is only about input that the task or its spec rules out, Claude writes those points in `$R/agreed-plan.md` as out of scope, names them in the report and builds. A plan the user changed gets a new count of two, under the next free numbers (`plan-check-3`, `plan-check-4`). For new logic, Codex supplies independent test cases in a `read` run and Claude writes them. On Big choices Codex still gives its own proposal first, as in "Decide together". After building, a fresh Codex review (step 6), and in Max quality a fresh Claude review too. A `STOP` or any blocking problem means Claude fixes it or takes it to the user with both views. Claude never overrides a veto on its own; the exception above covers the second plan check, never a review after building.

**In every lead mode, a plan or a verdict is never the user's approval.** Changing the goal, spending, deploying, destructive steps and anything that can't be undone stay theirs: ask before building.

**Planner:** Codex plans and reviews, Claude builds and tests. It spends less Codex usage than a Codex build and more than Supervisor. Codex gets a brief and the diff, never the conversation. Questions, look-ups and research go to Claude, unless a pairing play needs Codex's independent view.
1. **Plan.** For Standard work whose approach isn't obvious (several workable approaches, an unclear cause, or a change across parts that depend on each other), Codex writes the plan in one `read` run named `plan`: the approach, the files, the order, the acceptance checks, and the test cases for new logic, so that no separate test run is needed. Where the approach is obvious, or step 1 of the usage ladder holds Codex's planning back, Claude writes a short plan itself and no planning run is spent; new logic then still gets test cases from someone who didn't build it, as in pairing play 2 (in Planner: Codex lists them in one `read` run named `tests`, or a fresh Claude does where Codex may not run). One planning run per task.
2. **Challenge once.** Claude checks the plan against the user's goal, the code and the project's rules, and challenges it once: what is missing, what is riskiest, what is simpler. It saves the plan it will build as `$R/agreed-plan.md`, with one line per change it made and why. A real disagreement about the approach is settled by the cheapest test, or goes to the user with both views. There is no second planning run.
3. **Build and test.** Claude builds to the agreed plan in the task's worktree (step 2), writes the tests from the plan's cases and runs every check. Codex is not spent on running tests.
4. **Review.** One fresh Codex `review` run on the finished diff (step 6). Claude fixes what is confirmed, in the fix rounds of step 7. After each fix round that answered a blocking finding or changed logic, one more `read` run (`review-2`, then `review-3`, `review-4`) checks only those findings and changes; at the default limit the script allows four review runs per task, and the budget table's round limit is the hard stop. Only a fix round that changed no logic (wording, comments, formatting) gets no Codex run. In Max quality a fresh Claude reviews too. A `STOP` or any blocking problem means Claude fixes it or takes it to the user with both views. Claude never overrides a veto on its own.

Big decisions and risky changes are settled first with "Decide together", and creative work with "Options first", as in every mode.

**Lead:** read `references/lead-mode.md` before the mission plan. Codex plans the mission in batches and builds each one in its own worktree and session; Claude checks the plan against the user's goal, verifies every batch, commits and reports.

### Levels

Choose by what a mistake would cost. When two fit, take the higher.

| Level | When | What happens |
|---|---|---|
| **Small** | Under ~30 lines, one obvious answer, easy to undo | Claude does it in place and checks the result |
| **Standard** | A feature, a multi-file change, a hard bug with a clear approach | Brief, build, verify, review, fix (steps 2 to 7) |
| **Big** | A Big decision or a risky change, as defined above, however small the edit | Settle the decision first, then as Standard |
| **Creative** | All creative work, as defined above | Max quality. "Options first" when it sets or changes a direction; otherwise refine or extend the agreed direction without reopening it. Then build and verify as Standard where code is involved |

A task can be Big and Creative: settle what is being made and why first, then the options, then the build. An edit is Small only if it keeps the agreed behaviour and creative direction and adds no real risk, such as a typo or a spacing fix that follows the existing design.

## If Codex isn't available here

Complete "Set up the job" first. In a cloud session, treat Codex as unavailable. Otherwise run the check from the folder this file is in (on Windows, in Git Bash):

```bash
bash "${CLAUDE_SKILL_DIR}/cx.sh" check
```


It ends with `ready` when Git and Codex start and Codex is signed in with ChatGPT. It doesn't test the model: the first real run does. If it says anything else, or this is a cloud session, read `references/no-codex.md` and follow it before any work starts.

Never pass Claude's work off as Codex's: no plan, review or verdict under its name, and no report of one that didn't happen. Never install Codex without the user's OK, sign in for them, or copy a Codex login from another machine. A limit or a failed run on a working setup is different: follow step 5.

## Big decisions, creative work and pairing plays

- **A Big decision or a risky change:** read `references/big-decisions.md` ("Decide together") before any plan is written. Both models think separately, the assumption most likely to sink the choice is tested, and both sign the plan with `VERDICT: GO`. Two GOs are never the user's approval.
- **Creative work, images and video:** read `references/creative.md` ("Options first") before anyone makes anything. Where the work sets or changes a direction: at least three directions, some from each model, judged blind; the user's taste decides anything that sets a brand, a look or a public voice.
- **Pairing plays:** read `references/pairing-plays.md` when one of these triggers is met or the user asks. They work in any mode.
  1. Claude failed twice at the same problem: a second opinion from Codex, read-only.
  2. New logic at Standard level and up: independent test cases from someone who didn't build it.
  3. A fact that may have changed, or a research question: a fact check with sources.
  4. A big choice between finished options: blind judging.
  5. Writing that others will read: draft and critique.
  6. Before committing to a plan, a launch or a big decision: a red team.
  7. A new or changed skill, prompt, AGENTS.md or CLAUDE.md: a review before it is used.

## 1. Check limits

Both the Claude plan and the ChatGPT plan have usage limits, and either can run out mid-task, sooner in Max quality and on smaller plans.

- **Codex:** run `bash "${CLAUDE_SKILL_DIR}/cx.sh" limits` before the first Codex run of a task. The script also checks before every run and prints the step again after it, so follow the newest one. It scans Codex's session files of the last 8 days on this computer and keeps only the numbers of the newest usage record; nothing of the conversations is kept or shown. If a newer file can't be read (a compressed one needs the `zstd` program), it says so and gives step unknown. The numbers are for the whole account, so Codex use in other projects counts. It prints each window the plan reports (the week, and 5 hours on some plans), how much of its time has gone, when it resets, whether extra credits are on, and a step:
  - **Step 0, on pace:** use the roles that were chosen. With `codex_run_to` in `plans.md` the user lets Codex run ahead of pace up to that percentage of the week: steps 1 and 2 start only there, and the script says so.
  - **Step 1, ahead of pace** (usage 10 points or more ahead of the clock; pace is judged only for a window of a day or more, so a 5-hour window counts from step 3 on): Codex stops building work that is not in Max quality, in Lead too. Claude builds it and fixes it, and Codex gives one review of the result. Its part in Max quality work stays. In Planner, Codex stops planning that work instead: Claude plans it, and Codex still reviews it as in step 4 of Planner. Tell the user in one line.
  - **Step 2, far ahead of pace** (20 points or more): Codex runs only for work in Max quality: Big decisions, risky changes, creative work, and any task the user put in Max quality. Claude plans, builds and fixes the rest, in Lead too and also where Codex built it earlier, and fresh Claude takes Codex's other reviews, tests and research. Tell the user.
  - **Step 3, 85% or more used:** tell the user the number and the reset time, and wait for their answer before any Codex run. The script refuses the run until then. Once the user has said Codex may run for this task, put `CX_LOW_OK=<the task's run folder name>` in front of `bash`. Never set it without their answer. Work that is not in Max quality doesn't wait for that answer: it goes on without Codex as in step 2, under the same conditions. What still needs Codex at this step is Max quality's gates, one run each.
  - **Step 4, the limit is reached, the record shows a full 100% used (99.1% is shown as 99% and is step 3), or it says a limit or spend cap is reached:** the script stops Codex. Follow "Limit reached" in step 5. After the user's OK and `resume`, the script says that the last record still shows the limit but runs may start: go by that line. If `plans.md` has `codex_out: carry-on`, ordinary work that is not in Max quality carries on with Claude alone straight away ("Limit reached" in step 5).
  - **Unknown:** there is no recent record, or its reset time has passed. A passed reset time doesn't prove the window was reset, and the old number no longer counts either. Say the usage is unknown, and ask before a Big task or a long run. A short ordinary run may go ahead; its own record gives the next reading.

  Steps 1 and 2 follow "Resolve the roles once": they never remove a gate that Max quality or the project requires, and they move only roles the user didn't name today. They apply where the project lets Claude do the work and this session's model may do it. **When `plans.md` says Claude is the tighter plan,** the script's step says to ask instead: do that. The script can't see Claude's usage, so when Claude's own usage is low (next point), ask too before moving work to Claude. If extra credits are on, tell the user once that Codex can spend them past the plan's allowance.
- **Claude:** the app's usage view, if visible. It has a 5-hour window as well as a week. Over ~85%, tell the user which window is low and when it resets, then wait for their answer before more heavy Claude work. For ordinary work, recommend Auto with Codex-first where the project allows it and Codex is at step 0.
- **Both low, or one low and the other unknown:** recommend pausing until the nearer reset. For big, risky or creative work, carry on in Max quality only if what's left is clearly enough for the whole task, checks and fixes included. If that can't be told, pause and ask.
- Never skip a required check, review or safety rule to save usage.
- **Before any long run,** write the session ID, the state and the next step to `$R/next.md`, so a limit in the middle doesn't lose the work.

## 2. Prepare

1. **Batch.** One task is one Codex job holding every related requirement. Never one small step per run. Split it only where the parts can be built and checked separately, and then each part is a task of its own. With more than about 10 separate requirements, look for such a split before the build; if there is none, say so to the user. (A starting number: in one set of 93 tasks, those with three or more repairs had a median of 20 requirements, those with none had 9.) Make the worktree before the first run and point read-only runs at it too. The exception is a project without a Git commit yet (step 4). A `read` run may use the same project's main checkout when the project's rules need that (a judge, for example); the script refuses if it holds env files.
2. **Uncommitted work.** First run `git -C "$P" rev-parse --show-prefix`. If it prints anything, the folder sits inside a bigger repo: stop and ask the user which one is the project, because Codex would get all of it. If the project has no Git commit yet, go to step 4. Otherwise run `git status --short` in it. The worktree starts from the last commit, so if the task depends on uncommitted changes, stop and ask the user to commit them first, or to let Claude do it.
3. **Secrets, before anything is created or run.** Never copy a real `.env` or live keys into a worktree or a run folder: Codex, install scripts and logs could read them. The worktree would also include any that are committed, so the script in the next step checks the exact commit first and stops if it finds one. Then tell the user. Use the example file or made-up test values. If the task can't be tested without a real key, ask the user.
4. **Worktree and run folder.** They live in `codex-handoff` in the user's home folder, never inside OneDrive, iCloud or Dropbox. A user can move them with two optional settings (environment variables, full paths): `CODEX_HANDOFF_HOME` moves the whole folder (runs and log), `CODEX_HANDOFF_WORKTREES` moves only the worktrees. The commands below and the script follow them; never hard-code `~/codex-handoff`. Keep Codex's output out of the repo. If there is no project repo yet (a logo, a one-off design), ask the user where it should live before any `build` run.

   **A folder with no Git commit yet** (check with `git -C "$P" rev-parse --verify HEAD`): read `references/no-git-yet.md` first. A `read` run needs no repo; before the first `build`, Git is set up with the user's OK.

   **Make the worktree.** Run this in Bash (Git Bash on Windows); if any line fails, stop and fix the cause, because later commands would otherwise hit the main checkout:

   ```bash
   set -e
   P="/full/path/to/the/project"; SLUG="short-task-name"
   NAME="$(basename "$P" | tr ' ' '-')-$SLUG"; H="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"; WT="${CODEX_HANDOFF_WORKTREES:-$H/worktrees}"; W="$WT/$NAME"; R="$H/runs/$NAME"
   mkdir -p "$H/runs" "$WT"
   [ -z "$(git -C "$P" rev-parse --show-prefix)" ]   # fails if P is only a folder inside a bigger repo
   mkdir "$R"   # fails if this name was used before: pick a new SLUG. Leave this line out only if this same task's planning run made the folder
   BASE=$(git -C "$P" rev-parse HEAD); echo "$BASE" > "$R/base.txt"
   FILES=$(set -o pipefail; git -C "$P" ls-tree -r -z --full-tree --name-only "$BASE" | tr '\n\0' '?\n')
   if grep -iE '(^|/)(\.env|\.dev\.vars)(\.[^/]*)?$|\.(pem|p12|pfx|key)$|credentials[^/]*\.json$|(^|/)\.?credentials(\.(ya?ml|ini|toml))?$|service-account' <<< "$FILES" | grep -viE '\.(example|sample|template)$'; then
     echo "STOP: check these committed files for real secrets"; false
   fi
   git -C "$P" worktree add "$W" -b "cx/$SLUG" "$BASE"
   cd "$W"
   ```
   Then `bash "${CLAUDE_SKILL_DIR}/cx.sh" piece start "$R"`, in every mode and also when Claude builds. It starts nothing: it keeps the time, so that step 8 can record what the task took. If a planning run made the folder, do this before that run.
5. **Install** (skip it when there are only `read` runs, or the project has nothing to install yet), from inside the worktree (`cd "$W"` first in every new call), with the project's own package manager and lockfile (`npm ci`, for example).
6. **Checks.** Read `package.json` and the project's plan to list the exact checks that apply, including required evidence or phase gates.

## 3. The brief

Short and complete. Point to files; don't paste them. Never put secrets in it.

- **Goal:** one sentence on what the user will see.
- **Requirements:** numbered, one thing each, so that none gets lost and the report can answer each one. Number the cases and the "must agree with" places too, each kind with its own letter: `1`, `C1`, `M1`.
- **Acceptance checks:** observable and testable.
- **Cases:** what must happen when it comes twice, late, in another order, is interrupted, meets old data or is only half there. Only the ones that can happen here, each with the result expected; take them from the plan where it lists them. If the right result isn't known, settle it before the build instead of leaving it to the builder.
- **Must agree with:** the other places that hold the same rule, number or text (code, tests, docs, settings, another language), so that the change reaches all of them. Leave it out when there are none.
- **Why:** who it's for and what matters most, so the builder can make good choices where the brief is silent.
- **Where:** the files or areas to start from, and the project's AGENTS.md.
- **Lessons:** the lines of this project's lessons file (step 8), if it has one, as checks the work must pass. They are what reviews of earlier tasks here found, so the first build shouldn't repeat them.
- **Limits:** what not to touch, plus the project rules that apply. No new dependencies unless named. Stay in scope. Don't commit, push, deploy, send anything outside, spend money or use real accounts.
- **Allowed files:** In a build brief, add one optional line such as `May change: README.md, src/, tests/login test.sh` with comma-separated paths from the project root. A trailing `/` includes everything inside that folder, and the script reports any changes outside the list without undoing them or changing the exit code.
- **Tests:** run only the tests related to the change, each in one-shot mode (no watch mode) with a time limit. Claude runs the full check.
- **Freedom:** what the builder may decide alone. Name the outcome, not the method, unless the method matters. Ask it to say so if it sees a better way, rather than quietly following a weak brief or quietly changing the scope.
- **Answer each:** one line of its own that names every numbered point, such as `Answer each: 1-9, C1-C4, M1-M2`. A `build` or `fix` run is refused without it. The script then tells Codex to end its report with one line per point (`done`, `not done` or `not checked`, the files, and what was run or looked at to see it, or the reason) and says after the run which points have no such answer (step 6). Don't describe that form in the brief. `Answer each: none` is only for work that can't be answered point by point, such as open-ended visual exploration.
- **Report:** before those lines: files changed, tests run with results, choices made and why, weakest part of the work, anything left open.

## 4. Run

Always use the script next to this file, in Bash (Git Bash on Windows). It picks the model (`gpt-6.3-astra`; `CX_MODEL=<name>` changes it), reasoning effort (`xhigh` for `read`, `high` for `build` and `fix`; put `CX_EFFORT=medium`, `high`, `xhigh` or `max` in front of `bash` to match the budget mode or the difficulty; Max quality needs `CX_EFFORT=xhigh` on `build` and `fix`), sandbox and time limit (30, 90 and 60 minutes), writes only in a linked `cx/` worktree in the worktrees folder that has the same name as the run folder, refuses to read a main checkout that holds env files, refuses a build or fix brief without its "Answer each" line (step 3), resumes only a session that built in this worktree, and keeps each run's files apart. It prints the tokens each run used in its last line, and adds a line for every run to `runs-log.csv` in the codex-handoff folder (mode, effort, minutes, the result, the account's usage before and after, the version of this plugin, and how many points the report answered well, such as `7/9`), refuses fix runs and runs named `review...` past the round limit (step 7), and prints `CODEX IS STOPPED` when Codex's limit is reached, after which it refuses every run until the user's OK (step 5), unless it says the stop could not be saved. That run exits with 3, or with 0 if its own work finished: then its result is good and Codex is stopped all the same. When a task runs in other modes than `plans.md` names, put `CX_BUDGET="<mode>"` and `CX_LEAD=<mode>` in front, so the log shows the modes really used. Put `CX_CLAUDE="<this session's Claude model>"` (for example `CX_CLAUDE="Opus 5.5"`) in front of every run, so the log shows which Claude model worked with Codex. The script refuses a run without it; `CX_CLAUDE=none` is for a run no Claude session is part of. Name every review run `review`, `review-2` and so on, so that the limit can count them.

```bash
CX="${CLAUDE_SKILL_DIR}/cx.sh"; NAME="project-short-task-name"; H="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"; R="$H/runs/$NAME"; W="${CODEX_HANDOFF_WORKTREES:-$H/worktrees}/$NAME"
CX_EFFORT=xhigh bash "$CX" build "$R" build "$W"   # Max quality; leave CX_EFFORT out for ordinary work; reads build-brief.md, answer in build.md
bash "$CX" read  "$R" plan-check "$W"     # reads plan-check-brief.md, answer in plan-check.md
CX_EFFORT=xhigh bash "$CX" fix "$R" fix "$W" "$SESSION"  # SESSION is the ID the build printed; reads fix-brief.md, answer in fix.md
```

The third argument names the run. Write `<name>-brief.md` in the run folder first. Each name works once, so nothing gets overwritten: number later rounds (`fix-2`, `review-2`). Shell variables don't survive between calls, so set them each time. Outside the script, use `codex.cmd` in PowerShell if plain `codex` is blocked there.

Run it in the background. The script prints the exit code, whether the turn finished, and the **session ID**. Record the ID in the log (step 8).

**Don't watch a run.** Every call reads this whole conversation again, so handling Codex can cost more Claude usage than the work it saves. The script has its own time limit and ends by itself. Until then, make no status calls, start no waiting loop and don't open the run's log: do other useful work, or end the turn and go on when the run's end is reported. Then read the script's result and the report once. Open the log only when the run failed or the result can't be explained without it, and then only its last lines. If the user asks how it is going, answer from one look. In a session that isn't told when a background job ends, one waiting command that returns at the end is right.

A `turn.completed` event plus exit code 0 means the process finished, not that the work is right: step 6 decides that. `error` items and stderr lines about unrecognized config settings, marketplace updates, model refresh, `codex_apps` MCP startup or "Reconnecting... n/5" are background noise, not failures, as long as the run went on to finish. Look into any other error.

## 5. When a run fails

Read that run's `<name>-exit.txt`, `<name>-stderr.txt` and the last events in `<name>.jsonl`. For anything but a reached limit, read `references/failures.md` and follow the entry that fits: not signed in, a settings problem, an API-key sign-in, a refused model or effort, an unknown error, a timeout or a hang, a sandbox refusal, a run without `turn.completed`. Never retry blindly, never change the user's Codex sign-in or settings without their OK, and never widen permissions on your own.

- **Limit reached** (`CODEX IS STOPPED`, with exit 3 unless that run's own work finished): the script has saved the stop in `codex-stopped.md` and refuses every Codex run until `cx.sh resume`. If it says the stop could not be saved, nothing blocks the next run: start none, and tell the user that the codex-handoff folder can't be written. Don't retry, not even to see whether it works again. A build or fix run that was cut off has its work in the worktree, and saved under the `refs/codex-handoff/` name the script gives. Save the session ID, the state and the next step in `$R/next.md`, and keep what is finished. Tell the user what stopped, what is saved and the reset time the record gives. **The user decides:** wait for the reset, use something they have (a reset, credits, another plan), or let Claude carry on without Codex. Never assume a reset, even after the reset time has passed. Run `bash "$CX" resume` only when the user has said Codex may run again.

  **If `plans.md` names a second account (`codex_backup:`),** a run that hits one account's limit goes on with the other one by itself, in the same call, and Codex stops only when both are out. The script says which account a run uses and when it changed: tell the user in the next report. Exit 4 means the run was cut off and could not go on by itself, and the last lines say why. Nothing is lost: start it again under a new name with a brief that says to go on from the work in the worktree. Runs return to the account that comes first once it has room again. A stop with both accounts out still waits for the user. Set a second account up, or change which comes first, only when the user asks. `references/backup-account.md` has the details.

  **If `plans.md` has `codex_out: carry-on`,** the user has already decided one part, and the script says so when it stops: ordinary work that is not in Max quality carries on at once with Claude alone, as below. Mark every such result "Not reviewed by Codex" in the report and in the commit or pull request text. Still report the stop, and still wait for the user on everything else: Big, risky and creative work, any task in Max quality, and starting Codex again.

  In Claude Code the plugin also adds two reminders for a session that forgot Codex is stopped. At session start it puts a stand-in `codex` first on `PATH` for Bash commands: while Codex is stopped, a plain `codex exec` (also from an older copy of the script, a wrapper or a nested shell) is refused there, and at other times it hands straight over to the real program. For PowerShell commands, which don't get that `PATH`, a hook refuses the plain forms. And when there is something to say, a line at session start says that Codex is stopped, or how much was used after the last logged run (no line before the first logged run, or when that run recorded no usage); that line is not the current step: `cx.sh limits` gives it. These are reminders, not locks: a call by full path or as `codex.cmd` gets past them. They back these rules up and don't replace them. A copy of this skill installed without the plugin has none of them.

  **While Codex is stopped,** no rule in this skill sends anything to Codex: not Supervisor's checks, not a Lead batch, not Planner's plan or review, not a fix by "whoever built it", not work moved from a smaller Claude model. If the user lets Claude carry on, or `codex_out: carry-on` is set:
  - **Ordinary work that is not in Max quality:** Claude takes Codex's roles where the project allows it. It plans, builds, and fixes what Codex built, and a fresh Claude reviews in place of fresh Codex. The report names the steps Codex did and the ones it missed.
  - **Roles the project gives only to Codex:** blocked. Say which.
  - **Big, risky or creative work, and any task the user put in Max quality:** Claude prepares what doesn't need Codex (facts, the brief, its own proposal or options). It builds nothing of that task on `codex_out: carry-on` alone. Only where the user themselves, after this stop, said Claude may carry on with that task, and both models had already given their `GO`, may Claude also build and a fresh Claude review, labelled "Claude only: same model family, less independent". Every Codex step that was skipped is owed: list them in `next.md` and in the report. Nothing that needs one goes ahead until Codex has done it: no `GO` on a Big decision, no pick of a creative direction, no merge and no release. Only the user waiving Max quality for that exact task, naming the step, changes that.

### Before a restart

When the user asks whether it is safe to restart the computer or Claude, run `bash "${CLAUDE_SKILL_DIR}/cx.sh" restart-check` and show its output. It reads the run folders and the list of processes and changes nothing. It says whether a Codex run is in progress (wait), which runs were cut off earlier, and which tasks had a Codex run in the last 12 hours, with a sentence to give each task's session afterwards. It covers Codex only: say separately what this session itself has in progress, and claim nothing about other sessions. A run that a restart cut off has a `-run.txt` and no `-exit.txt`; treat it as a failed run (read what it left in the worktree first) and give the next run a new name.

### Stuck processes

Every command gets a time limit, including Claude's own test runs. After every Codex run and every test run, whether it passed or failed, and again before `git worktree remove`, list leftover processes. The commands for Windows, Mac and Linux, and the three conditions for stopping one, are in `references/failures.md`. Never stop an editor, a terminal or anything uncertain: report it instead.

## 6. Verify

Codex's report is a claim, not evidence. Read full diffs and real output; for passing test logs, the exit code and counts are enough.

1. **Check the real change.** After a run the script prints how many points were answered well, and names the ones with no answer, `not done`, `not checked`, or without a check or a reason. Look at each of those before any reviewer starts: finish it, send it back, or find out why it can't be done. A point without an answer is not a formality: it is often one that was missed. The script reads only the form; whether `done` is true is yours to check. In the worktree, run `git status --short --untracked-files=all`, `git log --oneline <base>..HEAD` (empty, or only Claude's own commits) and `git diff <base>`, with the commit saved in `base.txt`, and read every new untracked file. An empty change means nothing was built: investigate before reporting.
2. **Run the full check yourself** (the checks listed in step 2). Every command gets a time limit, Claude's own test runs included, and the test runner's own timeout too where it has one; after a timeout, clear stuck processes as `references/failures.md` says before anything else.
3. **Use it.** Run the changed thing the way a person would and walk through each acceptance check, plus the edge cases most likely to break: empty, very long, wrong, repeated, slow, offline. For UI, look at the rendered result at desktop and phone sizes. Say plainly which checks couldn't be run.
4. **Test the tests.** For a bug fix, the new test must fail on the old code. For new logic, add independent tests (play 2).
5. **Read the diff yourself** against the acceptance checks and the project's rules, before any reviewer's findings can steer you.
6. **Fresh review,** by the reviewers the budget and lead modes name, limited to the roles the project allows. Fresh Claude is defined at the top. Fresh Codex means a new `read` run named `review`, never the builder's session. Give each one the goal, the acceptance checks, the project's rules, the worktree and the base commit, plus any evidence or Lead findings the project requires, but otherwise not Codex's report or Claude's opinion. It reads the diff, every new file (`git status --short --untracked-files=all` lists them, the diff doesn't show them) and the code around them, changes nothing, and returns numbered findings with file, line and a concrete way each one fails, then `VERDICT: GO` or `VERDICT: STOP`. Two reviewers don't see each other's findings. If the acceptance checks are numbered, an "Answer each" line works here too: the reviewer then says for each one whether it saw it hold (`ok`, `problem` or `not checked`). Leave it out where the project has its own form for reviews. For risky work, ask them to try to break the change.
7. **Weigh the findings.** Confirm each one in the code or by running it, then fix it or write down why it's wrong. A `STOP` blocks until it's fixed or the user decides. Then record what each Codex review was worth: `bash "${CLAUDE_SKILL_DIR}/cx.sh" findings "$R" <review run's name> <findings made> <findings confirmed>`. It adds one line to `$H/review-results.csv` and starts nothing.
8. **Ask whether it's good,** not only whether it passes: does it do what the user wanted, and is there a clearly better or simpler version? If yes, that goes in the fix round.
9. **Show the user Codex's full answer** (`<name>.md`), in the conversation the task came from, not only a summary. In a Claude project thread, post it in that thread. Runs started here don't appear in the Codex app.

## 7. Fix rounds

Put every confirmed problem into one numbered list. **Whoever built it fixes it** (in Two lanes a problem that survived two rounds goes to the other model). If Codex did, the list goes in `fix-brief.md` for a `fix` run (step 4) with the build's session ID, in the same worktree; show the user `fix.md` too. If Claude did, Claude fixes it.

**Number the findings `F1`, `F2` and so on, with the line `Answer each: F1-F5` (step 3).** The script asks for one answer per finding: `fixed`, `skipped` or `not checked`. Codex may skip a finding that is wrong, or whose repair would break something the task asks for, if it gives the evidence. Judge that evidence yourself. If it holds, record the finding as wrong and don't send it again; if it doesn't, send it back with the reason. Tests and checks from earlier rounds that are to be run again get their own points.

**A repair changes nothing else.** After a `fix` run the script saves what that round changed as `<name>-changes.diff`, without the work from before it, and names the files that no answer names. Read that diff before the review: every change must belong to a finding. Take out what doesn't, or have Codex take it out, also when it looks like an improvement, and say so to the user if it is worth a task of its own. When Claude does the repair, the same rule holds for Claude's own diff.

**Ask for the cause from the first round on.** For each problem, whoever fixes it gives the cause, looks for the same fault elsewhere in this change and fixes it there too, and adds a test that fails without the fix, or says why a test isn't possible. The same fault outside this change is reported, not fixed, so that the round stays small. Put this in the brief of every round (`fix-brief.md`, `fix-2-brief.md`, and so on), next to the list.

**Keep a repair from needing a repair.** Every fix brief also lists what earlier rounds fixed, each with its test, to be run again before the report. Where a fix has no test, the brief names the check that was done by hand, and that is repeated. When a finding is about a rule that an earlier round already changed, the builder first writes down every state that rule has to handle, with the right result for each, and turns that list into tests; only then does it change the code. If the right result for a state isn't known, that goes to the user or the plan, not into another patch.

Then verify again as in step 6; a fresh session in the same reviewer role checks each blocking finding and its fix.

**A follow-up review checks the fix, not the whole change again.** Its brief gives the goal in one line, the earlier findings by number with what was done about each, and the fix round's own diff (`git diff <commit before the round>..HEAD`; commit the round first; after a `fix` run it is also in `<name>-changes.diff`, as long as nothing was changed since). It asks for two things only: is each finding really fixed, and did the fix break anything in the lines it touched or in what calls them. It says that the rest of the change was reviewed already and is out of scope. The script runs a review named `review-2` or later at `high` effort; put `CX_EFFORT=xhigh` in front where the fix itself changed risky logic. If a fix round changed the design and not only the reported lines, say so and give that review the whole diff again as a first review would get it: it still counts as a review run.

The budget table sets the number of rounds. Keep going only while each one clearly makes progress. **If the same problem survives two rounds, no code changes until a new approach is written and checked,** in every mode. Whoever makes the next repair writes in `$R/approach.md`, in a few sentences: the real cause, why both repairs missed it, what will be done instead, and how that will be shown to work. A fresh session that took no part in the build or the repairs checks that text against the findings and the code (a `read` run named `approach-check`, or a fresh Claude where Codex wrote it or may not run) and ends with `VERDICT: GO` or `VERDICT: STOP`. One check: after a `STOP`, take both views to the user. If nobody can name the cause, use play 1 in a fresh session first. The check is no fix round, but it counts toward the task's expected size. When two rounds in a row patch the same rule in different places, the rule lives in the wrong place: move it rather than patch a third time.

**The limit is a hard stop.** After the last round the table allows, no further fix round starts, by Codex or by Claude, until the user answers. The one review that checks a fix round belongs to that round, the last one included, and no review follows it. Tell them what is still open, what each round changed, and the options: rethink the approach, one more round, accept it with the open points, or drop it. Big, risky and creative work stays in Max quality. A leftover that fits the Small level isn't a round: on ordinary work Claude may finish it, where the project allows it. The script enforces the limit for Codex runs: it counts 3 rounds (`CX_ROUNDS=1` or `2` in front of `bash` for a mode with fewer), and allows one more only with `CX_EXTRA_ROUND=<that run's name>`, after the user's OK for that round.

Whoever makes the last edit, rerun the full check on the exact version being committed. A change to logic after a `GO` needs a new look from a reviewer. Nothing with a failing required check gets merged.

**Same session or a new one?** Resume the task's session for its fix rounds, follow-ups and review feedback. Start a new one when the task changes, after a merge, when the session nears compaction, or after it went down a wrong path. Reviewers and judges always start fresh.

## 8. Log and finish

Small work skips this section: commit it only as the project allows.

1. **Commit.** Claude commits on `cx/<slug>`, because the Codex sandbox can't. Then merge or open a PR only as the project's rules and the user allow. First check whether a push, pull request or merge triggers a deploy: if it does, it counts as one. Never deploy without the user's OK.
2. **Log.** Add one row to `$H/handoff-log.csv` (`~/codex-handoff/handoff-log.csv` unless `CODEX_HANDOFF_HOME` is set). Create the file with this header if it's missing:
   `date,project,task,codex_session,claude_before,claude_after,codex_5h_before,codex_5h_after,codex_week_before,codex_week_after,minutes,fix_rounds,result`
   Use `n/a` for a window the plan doesn't report. Take the Codex figures from this task's lines in `$H/runs-log.csv`, which the script writes for every run. Each line also has the tokens that run used (input and output together, cached input included), or `n/a`, and the Claude model of the session that started the run (`CX_CLAUDE`), or `n/a`. `version` is the version of this plugin that ran, and `answers` the points answered well out of all, so that tasks built with different versions can be compared. The usage figures are readings of the whole account at that moment, so Codex use elsewhere in between is included. In `result`, name the budget mode the work actually ran in and note what the second opinion, the options or the review changed, so steps that never help can be dropped. `$H/review-results.csv` (step 6) shows per review how many findings held up and what the run cost: when a kind of review keeps confirming nothing, tell the user and let them decide whether to drop it. Never drop a review that this skill or the project requires on that evidence alone.
   **Every finished task in one line, whoever built it.** `runs-log.csv` knows only Codex's runs, so also run `CX_CLAUDE="<model>" bash "$CX" piece done "$R" <builder> <reviewer> <findings made> <confirmed> <repairs> <yes|no> [batch]`, with `claude`, `codex` or `both` for the builder and the reviewer (or `none`), the first review's findings (`n/a n/a` without a review), all repair rounds by either model, and whether the other model took over a repair. Put `CX_BUDGET` and `CX_LEAD` in front when the task ran in other modes than `plans.md` says. The script adds the time and what Codex and this Claude session used to `$H/pieces.csv`. It needs the start from step 2; without it, say so and don't make one up afterwards.
   **One session per task.** When the task is merged or handed over, write what the next one needs into the project's own notes and suggest a new session for it. Repairs and small follow-ups stay here: starting a session has its own cost, so don't start one for every question.
   **Lessons.** When a review finding was confirmed and is of a kind that could come back in this project (a rule the code must keep, a place that is easy to break, a check that was missing), add one line for it to `$H/lessons/<project>.md`, with the same project name as in the log: what must hold, in one sentence, without the story. Keep the file to 15 lines: merge lines that say the same, and drop one that the code or a test now enforces. If the project's own rules name a place for such lessons, use that place. Step 3 puts these lines in every brief.
3. **Clean up**, from the main checkout, only after the work is merged and `git -C "$W" status --short` is empty. Save any evidence the project requires first.

   ```bash
   git -C "$P" merge-base --is-ancestor "cx/$SLUG" HEAD && git -C "$P" worktree remove "$W" && git -C "$P" branch -d "cx/$SLUG"
   ```

   If the first command fails, the branch isn't in the main checkout's history (a squash merge also looks like this): leave everything and check. Never use `--force` or `-D` without the user's OK. Keep the run folder: it is small, and it may hold the only copy of a verdict or a failed attempt.
