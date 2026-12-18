---
name: codex-handoff
description: Use when a coding task is big enough to hand to Codex (OpenAI's coding agent, running GPT 6.3), such as a feature, a multi-file change or a hard fix; when a decision is big or hard to undo and needs a second strong opinion; or when design, content, images or video deserve several creative options before one is picked. Also use when the user says which Claude or ChatGPT plan they have or which runs out first, or names a budget or lead mode (Codex-first, Claude-first, max quality, best value, supervisor, "use lead mode for X"), and for a second opinion when stuck, independent tests, fact checks and web research, blind judging, draft and critique, red team, skill and prompt review, and images or code-rendered video made by Codex. Always use for consequential decisions, risky changes and creative work, whatever the size of the edit, including changes to a character's voice or behaviour. Skip only routine, low-risk edits with one obvious answer.
---

# Codex hand-off

Claude runs the task: it writes the brief, verifies the work and talks to the user. Codex (OpenAI's coding agent, running GPT 6.3) is the builder or the reviewer, as the user's plans and modes decide, an equal thinking partner on big decisions, and the independent challenger. Both should ask whether the idea solves the user's real problem before anyone builds it.

**Who is who below:**

- **Claude** is this session: it coordinates, and builds where a mode says so.
- **Fresh Claude** is a Claude subagent that hasn't seen this conversation, started on `claude_model` from "Plans first": the model the user chose, or else the strongest Claude model their plan offers (Opus where nothing stronger is offered).
- **Codex** is the builder or thinking partner, in its own session.
- **Fresh Codex** is a new Codex session that didn't build or plan the work.

Where a step needs fresh Claude and that model can't be started, say so and stop before that step. Never swap in a weaker model silently: the user may approve another one for that task.

Extra usage goes where it can change the outcome: competing ideas, testing the riskiest assumption, trying the real thing, independent review. It never goes on busywork: in a side-by-side test, long plans written for another model cost more and scored no better.

## Set up the job

If the project, the target or a key fact is missing from the request, ask one short question before any run.

Settle these in order, then do the work as **one** workflow. Tell the user the result in one line ("Max quality, Big: Codex and I each propose an approach, then Codex builds").

1. **Project rules.** Read the project's AGENTS.md, whatever it points to for current authority, and the project's memory. **Project rules beat this skill.** Pull out who may build, review or judge, the required approvals and verdicts, the evidence to keep, and limits on subagents, engine calls, data, spending, pushes and merges. Add those gates to the workflow even where this skill asks for less, and copy the limits into the brief.
   - Use only the roles the project allows. Where it names Codex as the judge, one fresh Judge session does the review. Don't run a second one to stand in for a barred Claude reviewer.
   - If the rules forbid a hand-off the user just asked for, show them the exact rule and ask.
   - Look for unfinished work: an open worktree, a run folder without a result, the project's status record. Check whether a run is still going before touching it. Resume only what the project's rules and current assignment allow. If the new task depends on it, hold the new task until that work has passed its gates.
2. **Plans:** which subscriptions the user has, and which Claude model this session runs on (below). The modes are chosen from them.
3. **Level:** how much care this task needs (below).
4. **Budget mode:** what to spend (below). Big, risky and creative work is always Max quality.
5. **Lead mode:** who leads (below). It overrides the budget table on who plans, builds and writes tests.

**Each planning, challenge and review step happens once.** When the project, a mode and the level all ask for the same step, do one run that satisfies the strictest of them.

**Resolve the roles once,** before any run: who plans, who builds, who writes the tests, who reviews, who fixes. Put the result in the one-line summary. Apply these in order. A later line never undoes an earlier one.

1. **Project rules** decide who may hold each role. Project limits cover every row below, including tests, fixes and fallbacks. If extra writers are barred, ask Codex for independent test cases in a `read` run where that is allowed, have the authorised builder add them, and let Claude try the result itself.
2. **Codex stopped.** While `cx.sh limits` says Codex is stopped, nothing below sends work to Codex ("Limit reached" in step 5).
3. **Max quality's gates** for big, risky and creative work: both models' own views, a `GO` from both on the final plan of a Big decision before building, and both reviews. No mode, model or usage step removes them.
4. **What the user said in this conversation** about modes or who does what. It beats a saved project default, and a project default beats the user's own `plans.md`.
5. **This session's Claude model** ("Which Claude is running") decides which of Claude's roles the session does itself and which go to a subagent on `claude_model`.
6. **The saved lead and budget modes** fill every role still open. The lead mode decides who plans, builds and writes tests. The budget mode decides the rest.
7. **Codex's usage step** (step 1) then moves only roles the user did not name in this conversation. If it would change what they asked for today, ask.

If a role is left with no one who is both allowed and able to do it, stop there and tell the user which role is blocked and by which rule. Don't fill it with the next best worker. Small work is Claude's in every mode, unless a project rule bars Claude from it.

**If a project accepts work on an exact commit,** Claude commits first and the reviewer judges that commit. A real change afterwards needs a new verdict.

### Plans first

The modes spend two subscriptions, so they are chosen from what the user actually has. Run `bash "${CLAUDE_SKILL_DIR}/cx.sh" plans`. It needs neither Git nor Codex. In a cloud session, keep the same lines in the project's memory instead, and read and save them there.

- **`plans: ok`:** it prints the user's plans and the modes they chose for them. Use those without asking again. If it also prints `Add this line now: codex_reports: ...`, add that line to `plans.md`, so that a later change of plan is noticed.
- **`plans: not set`, `incomplete` or `changed`:** ask once, in one message, before the first job: which Claude plan they have, which ChatGPT plan (the script prints the name Codex reports), and which of the two usually runs out first. Take plan names from the user and the script. Never state a plan's allowance or price from memory: they change. Then show the row of the table below that fits, recommend its first entry and let them choose. Save the answers as `plans.md` in the codex-handoff folder, every line exactly once, and tell them they can change it any time by saying so ("Codex runs out first now", "I upgraded my Claude plan"):

  ```
  claude_plan: <the name the user gave>
  claude_model: <the Claude model the user wants for reviews and big decisions; if they name none, the strongest the plan offers: the top of `/model` or of the subagent model list>
  chatgpt_plan: <the name, or none>
  codex_reports: <the plan name the script printed; if it printed none yet, leave the line out and add it when the script asks for it>
  tighter: codex | claude | neither | unknown
  budget: Codex-first | Claude-first | Best value | Max quality
  lead: Auto | Supervisor | Lead
  ```
- **No one there to answer** (a scheduled or unattended run): use the project's saved default. Without one, use Codex-first with Auto, as versions before 1.4.0 did, and say in the report that the plans aren't set.

| The user has | Recommend | Also fits |
|---|---|---|
| Both plans, and ChatGPT runs out first (`tighter: codex`) | Claude-first with Supervisor: Claude plans and builds, Codex reviews and gives its own proposal on Big choices | Max quality for everything, if the Claude plan rarely runs out |
| Both plans, and Claude runs out first (`tighter: claude`) | Codex-first with Auto: Codex plans and builds, Claude briefs and verifies | Best value. Lead for a long project |
| Both plans, and neither runs out (`neither`), or they can't say yet (`unknown`) | Codex-first with Auto. With `unknown`, look at `runs-log.csv` after a week of use and ask again | Max quality for everything |
| A Claude plan only (`chatgpt_plan: none`) | "If Codex isn't available here" applies to every job | |

`tighter` names the plan every mode protects. Step 1's ladder follows it. **When Codex is the tighter plan, Max quality runs as Supervisor,** unless the user named another lead mode for this work today: Claude plans and builds, and Codex keeps its own proposal, the plan check and the review, so its usage goes to the independent view and not to building. If the plans change, or the plan saved as the roomier one keeps running low, ask again and save the new answers.

### Which Claude is running

The split also follows the Claude model this session runs on, without being asked. Place the session by its model's class (its own system prompt names the model; if nothing does, ask, or in an unattended run treat it as mid-size), whatever the plan offers. Say the result in the one-line summary ("this session runs Sonnet, so Codex plans and a fresh Claude on Opus reviews"), and say nothing when this session runs Opus or stronger.

| This session runs | Claude does itself | What moves elsewhere |
|---|---|---|
| Opus, or a stronger model | Everything the modes give it | Nothing. Fresh Claude reviewers still start on `claude_model`, if that is stronger than this session's |
| A mid-size model (Sonnet) | Coordinates, builds to an agreed plan, runs the checks, tries the result | Plans, hard diagnosis and Claude's side of any Big, risky or creative decision. Its own read of a diff is not a review: every Standard task gets a fresh review, in Best value too |
| A small model (Haiku) | Coordinates only: writes down the request, runs the script and the checks, reports | All planning, judging and building beyond Small. Before Big, risky or creative work, tell the user and recommend switching this session to the strongest model |

- **Where the moved work goes:** to Codex, unless Codex is the tighter plan, the ladder (step 1) holds it back, or the step needs Claude's independent view. In those cases a subagent on `claude_model` does it. This session doesn't rewrite the content of that work. It still runs the checks, and sends what they find back to whoever did the work.
- **On a mid-size or small model,** Claude's own view in "Decide together", Claude's options and judgement in "Options first" and step 6's diff read come from a subagent on `claude_model`. Every "fresh Claude" starts on `claude_model` whatever this session runs on.
- **This session's own opinion never counts as one of the two views** on a Big decision while it runs a mid-size or small model, and it never overrules a review. Claude's view then comes from a fresh subagent on `claude_model`, and that view counts, also when the user chose a mid-size `claude_model`: name the model in the report ("Claude's view came from Sonnet"). A small `claude_model` gives no view that counts: stop and ask the user.
- **"Claude plans" and "Claude builds"** in Supervisor and Claude-first mean a subagent on `claude_model` for the parts this table moves. If the project bars subagents, or `claude_model` can't be started, stop and ask.
- **If `claude_model` is itself a mid-size model,** the table still applies: moved work goes to Codex where it may, Claude's side comes from a fresh subagent on `claude_model`, and the user is told once that no stronger Claude model is in use.
- **If the session's model changes during the work** (the user switches it, or a limit moves it), apply this table again from that point and tell the user. Finished work and verdicts already given stand. Unfinished work stays where it is only if the new model may do it.

### Budget modes

**Big decisions, risky changes and creative work always run in Max quality,** whatever mode is the default, saved or named for the conversation. Only the user explicitly overriding Max quality for that exact task changes it; naming a mode is not enough, and an override never waives a safety rule, a required decision or an independent review. The mode they picked covers everything else. Reassess each batch: it goes back to that mode only when it carries out an agreed direction, brings no new Big decision, and is neither risky nor creative. Work that qualifies stays in Max quality through its checks and fixes.

- **Big** means a consequential choice that is expensive to reverse, sets the architecture or product direction, or commits a lot of future work. Several batches or several possible approaches are not enough on their own.
- **Risky** means a mistake could do real harm to security, permissions, privacy, money, data or availability: auth, payments, personal data, data loss, migrations and deploy setup always count.
- **Creative** means human taste decides how good it is, in anything people see, hear, read or experience, including the prompts and settings that shape it: portraits, character voices, dialogue, a new design, a brand, a story.

For the rest, the user picks a mode with a line such as "use max quality" or "Claude-first for this project". It lasts for that conversation. If they say "always", save it as the project's default in that project's memory; if they say "everywhere", save it in `plans.md`. With nothing named, use the project's default, then the modes in `plans.md`, then **Codex-first**.

| | **Codex-first** | **Claude-first** | **Best value** | **Max quality** (always for big, risky and creative) |
|---|---|---|---|---|
| For | Spending Codex usage, sparing Claude's | Spending Claude usage, sparing Codex's | The most result per unit of usage | The best result, whatever it uses |
| Plans | Codex, as part of the build | Claude | Codex, as part of the build | Big: "Decide together". Otherwise Codex, with Claude's challenge |
| Builds | Codex, including medium tasks | Claude | Codex | Codex. Claude when Codex is the tighter plan |
| Research, diagnosis | Codex | Claude | Codex | Both when it matters |
| Tests for new logic | A fresh Codex session | A fresh Claude subagent | The builder; Claude adds the missing edge cases | The model that didn't build it |
| Independent review | Fresh Codex | Fresh Claude | None beyond Claude's own check, when this session runs Opus or stronger | Fresh Claude and fresh Codex |
| Creative options | | | | Both make them, both judge blind |
| Fix rounds | Up to 3 | Up to 3 | 1 (`CX_ROUNDS=1`) | Up to 3 |
| Codex's effort | Script defaults; `medium` for simple lookups | Script defaults; `medium` for simple lookups | `medium` | `xhigh`; `max` for the hardest decision |

**In every budget mode:** safety and project rules hold, and Claude reads the diff and runs the checks itself (step 6). Risky changes always get an independent review. Choices that are hard to undo always need both models to agree, or the user's recorded decision. The fix-round limit is a hard stop (step 7).

### Lead modes

Set the same way ("use lead mode for this project"). With none named, use the project's default, then `plans.md`, then **Auto**.

| Mode | Claude | Codex |
|---|---|---|
| **Auto** (default) | Coordinates and verifies | As the budget mode says |
| **Supervisor** | Plans and builds everything itself, test files included | Reviews and can veto: the plan before any multi-file work, and every diff bigger than a small edit |
| **Lead** | Checks the plan against the user's goal, verifies, tests, reports, commits | Plans the mission and builds most of it |

**Supervisor:** before multi-file work, Claude writes a short plan to `$R/agreed-plan.md` and gets a `plan-check` verdict (below). For new logic, Codex supplies independent test cases in a `read` run and Claude writes them. On Big choices Codex still gives its own proposal first, as in "Decide together". After building, a fresh Codex review (step 6), and in Max quality a fresh Claude review too. A `STOP` or any blocking problem means Claude fixes it or takes it to the user with both views. Claude never overrides a veto on its own.

**Lead:**
1. Codex's mission plan is a `read` run named `plan`: batches of work, each with its acceptance checks. Its answer is saved as `$R/plan.md`. For a Big mission this is also Codex's half of "Decide together", so Claude writes its own view before opening it.
2. Claude checks the plan against the user's goal and the project's rules, and challenges it once: what is missing, what is riskiest, what is simpler. Anything that changes the goal or can't be undone goes to the user before building.
3. Codex builds each batch with steps 2 to 7, one worktree and one **new** session per batch, with the brief pointing to the approved plan. A new worktree starts from the main checkout's current commit, so a batch that depends on an earlier one waits until that one is merged there.
4. Claude verifies each batch, commits, reports and ships. Deploys still need the user's OK. Check limits (step 1) before every batch.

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

It ends with `ready` when Git and Codex start and Codex is signed in with ChatGPT. It doesn't test the model: the first real run does. Otherwise it says what is wrong:

- **Sign-in or settings problem:** follow step 5 and stop. The fallback below doesn't apply.
- **Git or Codex is missing or doesn't start:** tell the user in plain words, point them to the setup guide at https://github.com/fshadrin/skills/tree/main/plugins/codex-handoff and offer to help fix it. Use the fallback only if they'd rather go on without Codex.
- **Cloud session:** use the fallback.

1. **Say so first,** in one line: Codex can't take part here, and the work can move to a Claude Code session on the user's own computer.
2. **Never pass Claude's work off as Codex's.** Don't write a plan, review or verdict under its name, and don't report one that didn't happen.
3. **Ordinary work:** Claude may build it where the project's rules and the selected lead mode allow. Keep all required independent tests and reviews, using fresh Claude where permitted. If a required step specifically needs Codex, stop before that step. The report says Codex didn't see the work.
4. **Big, risky or creative work, and anything the project reserves for Codex:** prepare what doesn't need Codex (facts, the brief, Claude's own proposal or options), save it where a session on their computer can get it, and stop there. The user may explicitly override Max quality for that exact task; permission to work without Codex alone is not that override. With that override, "While Codex is stopped" in step 5 says what Claude may do. Project rules, required decisions, independent reviews and safety gates still apply. If any can't be met, stop.

Never install Codex without the user's OK, sign in for them, or copy a Codex login from another machine. A limit or a failed run on a working setup is different: follow step 5.

## Decide together

1. **Think separately.** Send Codex a `read` run named `plan` with the goal, the facts, the limits and the criteria. Don't hint at what Claude prefers, and invite it to challenge the goal as stated. While it runs, Claude writes its own view in the session's scratch folder, finished before opening Codex's. Each gives the recommendation, the best alternative, what it would remove or simplify, what would prove it wrong, and the cheapest test of that.
2. **Test before agreeing.** Run the cheap test of the assumption most likely to sink the choice, **even when both agree**: two models can share a mistake. Settle differences the same way, with the code, the docs or a small prototype. A third approach that joins independently proven strengths is fine. A compromise that weakens both is not.
3. **Both sign.** Save the result as `$R/agreed-plan.md`, with one line per difference saying what settled it. A new `read` run named `plan-check` answers with numbered findings, blocking ones first, argues how this could fail, and ends with `VERDICT: GO` or `VERDICT: STOP`. Claude must be at GO too. A real change to the plan afterwards needs a new verdict.
4. **Still apart after one more exchange:** take both views to the user with a recommendation. Neither model overrules the other.

Two GOs are never the user's approval. Changing the goal, spending, deploying and destructive steps stay theirs.

## Options first (creative work)

1. **Set the target.** Who it's for, what they should feel or do, the project's visual direction or voice, real references, clichés to avoid, and 3 to 5 judging criteria, fixed before anyone makes anything. Let the makers challenge the brief.
2. **Make at least three directions in total,** some from each model, without seeing each other's. Where only Codex can make the thing itself (painted or photo-like images), Claude writes its own directions as full image briefs and a separate Codex session renders them as written. Each is a different idea that fits in one sentence, not the same idea in another colour or tone, and at least one is bold enough to fail. If something exists already, it competes too. Make them real enough to judge: a rendered screen, an actual image, the opening paragraph.
3. **Judge blind.** Shuffle them, label them A, B, C, and strip names and hints. Judges start fresh, rank them all against the criteria, name the one thing worth stealing from each loser, and may reject every one. Each model tends to favour work from its own family, so never use a single judge from the family that made an option. When both families made options, use one judge from each. If the project bars one, use objective checks or the user's eye, and say so.
4. **Pick.** For anything that sets a brand, a look or a public voice, show the user the best two or three side by side with a recommendation: their taste decides. Otherwise take the winner and tell them. If the judges disagree, settle it with a practical test against the criteria, such as whether a person can do the task on that screen.
5. **Refine** while you can name a specific improvement, looking at the rendered result each time. If every option is dull, go back to step 2 with a new angle rather than polishing a weak one.

## Pairing plays

General ways Claude and Codex work together in any project, coding or not. They work in any mode, and the budget table says which model researches or diagnoses unless the play needs the other one's independent view. Use one when its trigger below is met or the user asks, and don't stack runs that cover the same risks: a red team and a plan check on one plan are one run. Use a `read` run (step 4; only play 2 may need a `build` run), and show the user Codex's full answer.

1. **Second opinion when stuck.** After Claude fails twice at the same problem (a bug, a failing test, an error it can't explain), stop guessing and hand Codex a read-only diagnosis. The brief gives the symptom, what was tried and how each attempt failed, and where to look. It asks for the root cause with evidence and the smallest fix, not for the fix to be applied. The authorised builder applies the fix under the task's existing quality and review requirements.
2. **Independent tests.** For new logic at Standard level and up, independent test cases come from someone who didn't build it. Project limits decide first who may write them, then the lead mode, then the budget mode. In Supervisor, or where only one writer is allowed, Codex lists the cases in a `read` run and the authorised builder adds them. Otherwise follow the budget table. Only when a separate Codex test writer is selected does it use a `build` run whose brief allows changes to test files only. Tests come from the spec, not the implementation. A failing test means either a bug or a misread spec: settle which before changing anything.
3. **Fact check and research runs.** Codex can search the web from `codex exec`. Send it facts that may have changed (library and API versions, prices, dates, product claims) or a research question, read-only. The brief asks for each answer with its source URL and a clear "not found" when it isn't. When a decision rests on a claim, Claude opens the source itself.
4. **Blind judging.** For a big choice between finished options (an approach, a design, a draft): steps 1, 3 and 4 of "Options first".
5. **Draft and critique.** For writing that others will read (docs, specs, posts, emails, reports), one model drafts and the other critiques, read-only. The critique is a numbered list: unclear passages, weak or unsupported claims, wrong tone for the reader, what's missing, and what is bland enough to cut. The drafter revises, and the critic reads it once more if the first round found something serious.
6. **Red team.** Before committing to a plan, a launch or a big decision, the other model argues against it, read-only. The brief asks for a pre-mortem ("it's six months later and this failed: the most likely reasons"), the riskiest assumptions, and the cheapest test for each. Claude brings the serious points to the user alongside the plan, not buried under it.
7. **Skill and prompt review.** Before a new or changed skill, prompt, AGENTS.md or CLAUDE.md is used, Codex reviews it read-only for gaps, ambiguity, rules that contradict each other, and cases where a model would misread it. The authorised builder applies the fixes, under the task's own quality and review requirements. Changes to the user's own rule files still need their OK.

## Images and video

- **Images:** Codex has built-in image generation (its `imagegen` skill), and it works from `codex exec`. Use it for icons, illustrations, mock photos, textures and sprites. It writes files, so use a `build` run. The brief names the idea, size, style, background (transparent or not) and the exact path to save to, and asks for the directions assigned in "Options first" and no extra ones. Codex keeps its own copy in `~/.codex/generated_images/<session-id>/`. Claude looks at every image at full size before using it, and sends weak ones back with the exact fault.
- **Video from code:** Codex has no video model. Motion graphics, app demos, explainers, animated charts and title cards are rendered from code. The project rules, lead mode and budget mode choose the builder, whatever the length; creative videos run in Max quality. The builder writes and renders the project (Remotion, ffmpeg or a video skill the user has installed). When setting or changing direction, choose between still key frames of several directions before rendering one in full. Otherwise keep the agreed direction. Claude watches the finished video from start to end, checking timing, transitions and sound as far as its tools allow, and says what it couldn't check (for example, sound).
- **Realistic footage** (filmed-looking people or scenes) needs a real video model. That usually costs money: ask the user first.

## 1. Check limits

Both the Claude plan and the ChatGPT plan have usage limits, and either can run out mid-task, sooner in Max quality and on smaller plans.

- **Codex:** run `bash "${CLAUDE_SKILL_DIR}/cx.sh" limits` before the first Codex run of a task. The script also checks before every run and prints the step again after it, so follow the newest one. It reads only Codex's last saved usage record, never the conversation. The numbers are for the whole account, so Codex use in other projects counts. It prints each window the plan reports (the week, and 5 hours on some plans), how much of its time has gone, when it resets, whether extra credits are on, and a step:
  - **Step 0, on pace:** use the roles that were chosen.
  - **Step 1, ahead of pace** (usage 10 points or more ahead of the clock): Codex stops building ordinary work, in Lead too. Claude builds it and fixes it, and Codex gives one review of the result. Its part in Big decisions stays. Tell the user in one line.
  - **Step 2, far ahead of pace** (20 points or more): Codex runs only for work in Max quality: Big decisions, risky changes and creative work. Claude plans, builds and fixes ordinary work, in Lead too and also where Codex built it earlier, and fresh Claude takes Codex's other reviews, tests and research. Tell the user.
  - **Step 3, 85% or more used:** tell the user the number and the reset time, and wait for their answer before any Codex run. The script refuses the run until then. Once the user has said Codex may run for this task, put `CX_LOW_OK=<the task's run folder name>` in front of `bash`. Never set it without their answer.
  - **Step 4, the limit is reached, the record shows 100%, or it says a limit or spend cap is reached:** the script stops Codex. Follow "Limit reached" in step 5. After the user's OK and `resume`, the script says that the last record still shows the limit but runs may start: go by that line.
  - **Unknown:** there is no recent record, or its reset time has passed. A passed reset time doesn't prove the window was reset, and the old number no longer counts either. Say the usage is unknown, and ask before a Big task or a long run. A short ordinary run may go ahead; its own record gives the next reading.

  Steps 1 and 2 follow "Resolve the roles once": they never remove a gate that Max quality or the project requires, and they move only roles the user didn't name today. They apply where the project lets Claude do the work and this session's model may do it. **When `plans.md` says Claude is the tighter plan,** the script's step says to ask instead: do that. The script can't see Claude's usage, so when Claude's own usage is low (next point), ask too before moving work to Claude. If extra credits are on, tell the user once that Codex can spend them past the plan's allowance.
- **Claude:** the app's usage view, if visible. It has a 5-hour window as well as a week. Over ~85%, tell the user which window is low and when it resets, then wait for their answer before more heavy Claude work. For ordinary work, recommend Auto with Codex-first where the project allows it and Codex is at step 0.
- **Both low, or one low and the other unknown:** recommend pausing until the nearer reset. For big, risky or creative work, carry on in Max quality only if what's left is clearly enough for the whole task, checks and fixes included. If that can't be told, pause and ask.
- Never skip a required check, review or safety rule to save usage.
- **Before any long run,** write the session ID, the state and the next step to `$R/next.md`, so a limit in the middle doesn't lose the work.

## 2. Prepare

1. **Batch.** One task is one Codex job holding every related requirement. Never one small step per run. Make the worktree before the first run and point read-only runs at it too. The exception is a project without a Git commit yet (step 4). A `read` run may use the same project's main checkout when the project's rules need that (a judge, for example); the script refuses if it holds env files.
2. **Uncommitted work.** First run `git -C "$P" rev-parse --show-prefix`. If it prints anything, the folder sits inside a bigger repo: stop and ask the user which one is the project, because Codex would get all of it. If the project has no Git commit yet, go to step 4. Otherwise run `git status --short` in it. The worktree starts from the last commit, so if the task depends on uncommitted changes, stop and ask the user to commit them first, or to let Claude do it.
3. **Secrets, before anything is created or run.** Never copy a real `.env` or live keys into a worktree or a run folder: Codex, install scripts and logs could read them. The worktree would also include any that are committed, so the script in the next step checks the exact commit first and stops if it finds one. Then tell the user. Use the example file or made-up test values. If the task can't be tested without a real key, ask the user.
4. **Worktree and run folder.** They live in `codex-handoff` in the user's home folder, never inside OneDrive, iCloud or Dropbox. A user can move them with two optional settings (environment variables, full paths): `CODEX_HANDOFF_HOME` moves the whole folder (runs and log), `CODEX_HANDOFF_WORKTREES` moves only the worktrees. The commands below and the script follow them; never hard-code `~/codex-handoff`. Keep Codex's output out of the repo. If there is no project repo yet (a logo, a one-off design), ask the user where it should live before any `build` run.

   **A folder with no Git commit yet** (check with `git -C "$P" rev-parse --verify HEAD`):
   - **For a `read` run** (a second opinion, a plan, a document to review), the project doesn't need a repo. Make only a new run folder, `$H/runs/<project>-<task>` (with `H` set as in the block below) (pick another task name if it exists, since it may hold another project's files), put the brief and copies of the files it needs in it, and pass the run folder as the work folder too. If that is the whole task, skip the worktree.
   - **Before the first `build`,** tell the user in plain words that Git keeps a history so changes can be undone, and ask for their OK to set it up. Run `git init` if the folder isn't a repo. If `git config user.name` or `user.email` is empty, ask what name and email to record, mention that they become visible if the project is ever published, and set them for this project only. Look for secrets before adding files. Then commit the existing files, or use `git commit --allow-empty -m "Start"` in an empty folder. Then go on to the worktree below, like any other project.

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
5. **Install** (skip it when there are only `read` runs, or the project has nothing to install yet), from inside the worktree (`cd "$W"` first in every new call), with the project's own package manager and lockfile (`npm ci`, for example).
6. **Checks.** Read `package.json` and the project's plan to list the exact checks that apply, including required evidence or phase gates.

## 3. The brief

Short and complete. Point to files; don't paste them. Never put secrets in it.

- **Goal:** one sentence on what the user will see.
- **Acceptance checks:** observable and testable.
- **Why:** who it's for and what matters most, so the builder can make good choices where the brief is silent.
- **Where:** the files or areas to start from, and the project's AGENTS.md.
- **Limits:** what not to touch, plus the project rules that apply. No new dependencies unless named. Stay in scope. Don't commit, push, deploy, send anything outside, spend money or use real accounts.
- **Tests:** run only the tests related to the change, each in one-shot mode (no watch mode) with a time limit. Claude runs the full check.
- **Freedom:** what the builder may decide alone. Name the outcome, not the method, unless the method matters. Ask it to say so if it sees a better way, rather than quietly following a weak brief or quietly changing the scope.
- **Report:** files changed, tests run with results, choices made and why, weakest part of the work, anything left open.

## 4. Run

Always use the script next to this file, in Bash (Git Bash on Windows). It picks the model (`gpt-6.3-astra`; `CX_MODEL=<name>` changes it), reasoning effort (`xhigh` for `read`, `high` for `build` and `fix`; put `CX_EFFORT=medium`, `high`, `xhigh` or `max` in front of `bash` to match the budget mode or the difficulty; Max quality needs `CX_EFFORT=xhigh` on `build` and `fix`), sandbox and time limit (30, 90 and 60 minutes), writes only in a linked `cx/` worktree in the worktrees folder that has the same name as the run folder, refuses to read a main checkout that holds env files, resumes only a session that built in this worktree, and keeps each run's files apart. It also adds a line for every run to `runs-log.csv` in the codex-handoff folder (mode, effort, minutes, the result and the account's usage before and after), refuses fix runs and runs named `review...` past the round limit (step 7), and prints `CODEX IS STOPPED` when Codex's limit is reached, after which it refuses every run until the user's OK (step 5), unless it says the stop could not be saved. That run exits with 3, or with 0 if its own work finished: then its result is good and Codex is stopped all the same. When a task runs in other modes than `plans.md` names, put `CX_BUDGET="<mode>"` and `CX_LEAD=<mode>` in front, so the log shows the modes really used. Name every review run `review`, `review-2` and so on, so that the limit can count them.

```bash
CX="${CLAUDE_SKILL_DIR}/cx.sh"; NAME="project-short-task-name"; H="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"; R="$H/runs/$NAME"; W="${CODEX_HANDOFF_WORKTREES:-$H/worktrees}/$NAME"
CX_EFFORT=xhigh bash "$CX" build "$R" build "$W"   # Max quality; leave CX_EFFORT out for ordinary work; reads build-brief.md, answer in build.md
bash "$CX" read  "$R" plan-check "$W"     # reads plan-check-brief.md, answer in plan-check.md
CX_EFFORT=xhigh bash "$CX" fix "$R" fix "$W" "$SESSION"  # SESSION is the ID the build printed; reads fix-brief.md, answer in fix.md
```

The third argument names the run. Write `<name>-brief.md` in the run folder first. Each name works once, so nothing gets overwritten: number later rounds (`fix-2`, `review-2`). Shell variables don't survive between calls, so set them each time. Outside the script, use `codex.cmd` in PowerShell if plain `codex` is blocked there.

Run it in the background. The script prints the exit code, whether the turn finished, and the **session ID**. Record the ID in the log (step 8).

A `turn.completed` event plus exit code 0 means the process finished, not that the work is right: step 6 decides that. `error` items and stderr lines about unrecognized config settings, marketplace updates, model refresh, `codex_apps` MCP startup or "Reconnecting... n/5" are background noise, not failures, as long as the run went on to finish. Look into any other error.

## 5. When a run fails

Read that run's `<name>-exit.txt`, `<name>-stderr.txt` and the last events in `<name>.jsonl`, then:

- **Not signed in:** ask the user first, because `codex login` replaces any sign-in that is stored, even one Codex doesn't show. With their OK, start it with the program the script named and let them finish in their browser. Stop until it's done.
- **Sign-in unclear, or a settings problem:** stop, tell the user what the script said and find the cause. Don't change their Codex settings without their OK.
- **Signed in with an API key:** those runs are billed per use, not covered by the ChatGPT plan, so the script refuses. Tell the user and let them choose to sign in with ChatGPT. Never remove a login yourself.
- **Model or effort refused:** tell the user the exact reason Codex gave (the plan, an outdated Codex, a wrong name). Change the model (`CX_MODEL`) or lower the effort only with their OK.
- **Limit reached** (`CODEX IS STOPPED`, with exit 3 unless that run's own work finished): the script has saved the stop in `codex-stopped.md` and refuses every Codex run until `cx.sh resume`. If it says the stop could not be saved, nothing blocks the next run: start none, and tell the user that the codex-handoff folder can't be written. Don't retry, not even to see whether it works again. Save the session ID, the state and the next step in `$R/next.md`, and keep what is finished. Tell the user what stopped, what is saved and the reset time the record gives. **The user decides:** wait for the reset, use something they have (a reset, credits, another plan), or let Claude carry on without Codex. Never assume a reset, even after the reset time has passed. Run `bash "$CX" resume` only when the user has said Codex may run again.

  **While Codex is stopped,** no rule in this skill sends anything to Codex: not Supervisor's checks, not a Lead batch, not a fix by "whoever built it", not work moved from a smaller Claude model. If the user lets Claude carry on:
  - **Ordinary work that is not in Max quality:** Claude takes Codex's roles where the project allows it. It plans, builds, and fixes what Codex built, and a fresh Claude reviews in place of fresh Codex. The report names the steps Codex did and the ones it missed.
  - **Roles the project gives only to Codex:** blocked. Say which.
  - **Big, risky or creative work, and any task the user put in Max quality:** Claude prepares what doesn't need Codex (facts, the brief, its own proposal or options). Where both models already gave their `GO`, Claude may also build, and a fresh Claude may review, labelled "Claude only: same model family, less independent". Every Codex step that was skipped is owed: list them in `next.md` and in the report. Nothing that needs one goes ahead until Codex has done it: no `GO` on a Big decision, no pick of a creative direction, no merge and no release. Only the user waiving Max quality for that exact task, naming the step, changes that.
- **Failed with an error you don't know:** read `<name>.jsonl` before any retry. The script knows a reached limit from Codex's own messages and from how Codex classed the failed turn in its session file. If neither was there and the error still reads like a limit, a budget or a request for access, treat it as "Limit reached" and tell the user that the script did not save a stop.
- **Timed out (exit 124 or 137) or hung:** find the hanging command before retrying. Never rerun blindly. Then clear stuck processes (below).
- **Sandbox refused something:** `codex exec` rejects every approval request at once, since no one is there to answer. Tell the user what was refused. Don't widen permissions on your own.
- **No `turn.completed` event, or an empty answer file:** treat the run as incomplete, whatever the summary says.

### Stuck processes

A timeout may stop only the top process, above all on Windows. Test runners, esbuild and dev servers that Codex or the tests started keep running, hold file locks and block worktree removal.

- **Every command gets a time limit**, including Claude's own test runs. Use the test runner's own timeout too (for example `--test-timeout=20000`).
- **After every Codex run and every test run, whether it passed or failed**, list leftovers. On Windows (PowerShell):
  `Get-CimInstance Win32_Process | ? { $_.ProcessId -ne $PID -and $_.CommandLine -match '<worktree folder name>([\\/"'' ]|$)' } | select ProcessId,ParentProcessId,Name,CreationDate,CommandLine`
  On a Mac or Linux: `ps -axo pid,ppid,lstart,command | grep '<worktree folder name>' | grep -v grep`
  Stop one with `Stop-Process -Id <id> -Force` (Windows) or `kill <id>` (Mac, Linux) only if all three are true: its command line holds this task's worktree, it started after this run began, and it's a test runner, build tool, dev server or Codex process. Check its creation time again just before stopping it. Never stop an editor, terminal or anything uncertain: report it instead.
- A process started with a relative path won't show up here. If the worktree won't delete and the list is empty, report that rather than guessing.
- **Leftovers from somewhere else** (another worktree or the main checkout): report them to the user with their start times, and stop them only after their OK.
- **Before `git worktree remove`**, run the list again. A worktree that won't delete usually still has a process holding it.

## 6. Verify

Codex's report is a claim, not evidence. Read full diffs and real output; for passing test logs, the exit code and counts are enough.

1. **Check the real change.** In the worktree, run `git status --short --untracked-files=all`, `git log --oneline <base>..HEAD` (empty, or only Claude's own commits) and `git diff <base>`, with the commit saved in `base.txt`, and read every new untracked file. An empty change means nothing was built: investigate before reporting.
2. **Run the full check yourself** (the checks listed in step 2), with a time limit.
3. **Use it.** Run the changed thing the way a person would and walk through each acceptance check, plus the edge cases most likely to break: empty, very long, wrong, repeated, slow, offline. For UI, look at the rendered result at desktop and phone sizes. Say plainly which checks couldn't be run.
4. **Test the tests.** For a bug fix, the new test must fail on the old code. For new logic, add independent tests (play 2).
5. **Read the diff yourself** against the acceptance checks and the project's rules, before any reviewer's findings can steer you.
6. **Fresh review,** by the reviewers the budget and lead modes name, limited to the roles the project allows. Fresh Claude is defined at the top. Fresh Codex means a new `read` run named `review`, never the builder's session. Give each one the goal, the acceptance checks, the project's rules, the worktree and the base commit, plus any evidence or Lead findings the project requires, but otherwise not Codex's report or Claude's opinion. It reads the diff, every new file (`git status --short --untracked-files=all` lists them, the diff doesn't show them) and the code around them, changes nothing, and returns numbered findings with file, line and a concrete way each one fails, then `VERDICT: GO` or `VERDICT: STOP`. Two reviewers don't see each other's findings. For risky work, ask them to try to break the change.
7. **Weigh the findings.** Confirm each one in the code or by running it, then fix it or write down why it's wrong. A `STOP` blocks until it's fixed or the user decides.
8. **Ask whether it's good,** not only whether it passes: does it do what the user wanted, and is there a clearly better or simpler version? If yes, that goes in the fix round.
9. **Show the user Codex's full answer** (`<name>.md`), in the conversation the task came from, not only a summary. In a Claude project thread, post it in that thread. Runs started here don't appear in the Codex app.

## 7. Fix rounds

Put every confirmed problem into one numbered list. **Whoever built it fixes it.** If Codex did, the list goes in `fix-brief.md` for a `fix` run (step 4) with the build's session ID, in the same worktree; show the user `fix.md` too. If Claude did, Claude fixes it. Then verify again as in step 6; a fresh session in the same reviewer role checks each blocking finding and its fix.

The budget table sets the number of rounds. Keep going only while each one clearly makes progress. If the same problem survives two, the session is stuck: stop patching and use play 1 in a fresh Codex session, or rethink the approach. When two rounds in a row patch the same rule in different places, the rule lives in the wrong place: move it rather than patch a third time.

**The limit is a hard stop.** After the last round the table allows, no further fix or review starts, by Codex or by Claude, until the user answers. Tell them what is still open, what each round changed, and the options: rethink the approach, one more round, accept it with the open points, or drop it. Big, risky and creative work stays in Max quality. A leftover that fits the Small level isn't a round: on ordinary work Claude may finish it, where the project allows it. The script enforces the limit for Codex runs: it counts 3 rounds (`CX_ROUNDS=1` or `2` in front of `bash` for a mode with fewer), and allows one more only with `CX_EXTRA_ROUND=<that run's name>`, after the user's OK for that round.

Whoever makes the last edit, rerun the full check on the exact version being committed. A change to logic after a `GO` needs a new look from a reviewer. Nothing with a failing required check gets merged.

**Same session or a new one?** Resume the task's session for its fix rounds, follow-ups and review feedback. Start a new one when the task changes, after a merge, when the session nears compaction, or after it went down a wrong path. Reviewers and judges always start fresh.

## 8. Log and finish

Small work skips this section: commit it only as the project allows.

1. **Commit.** Claude commits on `cx/<slug>`, because the Codex sandbox can't. Then merge or open a PR only as the project's rules and the user allow. First check whether a push, pull request or merge triggers a deploy: if it does, it counts as one. Never deploy without the user's OK.
2. **Log.** Add one row to `$H/handoff-log.csv` (`~/codex-handoff/handoff-log.csv` unless `CODEX_HANDOFF_HOME` is set). Create the file with this header if it's missing:
   `date,project,task,codex_session,claude_before,claude_after,codex_5h_before,codex_5h_after,codex_week_before,codex_week_after,minutes,fix_rounds,result`
   Use `n/a` for a window the plan doesn't report. Take the Codex figures from this task's lines in `$H/runs-log.csv`, which the script writes for every run. They are readings of the whole account at that moment, so Codex use elsewhere in between is included. In `result`, name the budget mode the work actually ran in and note what the second opinion, the options or the review changed, so steps that never help can be dropped.
3. **Clean up**, from the main checkout, only after the work is merged and `git -C "$W" status --short` is empty. Save any evidence the project requires first.

   ```bash
   git -C "$P" merge-base --is-ancestor "cx/$SLUG" HEAD && git -C "$P" worktree remove "$W" && git -C "$P" branch -d "cx/$SLUG"
   ```

   If the first command fails, the branch isn't in the main checkout's history (a squash merge also looks like this): leave everything and check. Never use `--force` or `-D` without the user's OK. Keep the run folder: it is small, and it may hold the only copy of a verdict or a failed attempt.
