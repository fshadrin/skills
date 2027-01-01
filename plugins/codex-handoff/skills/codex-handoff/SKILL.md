---
name: codex-handoff
description: Use when a coding task is big enough to hand to Codex (OpenAI's coding agent, running GPT 6.3), such as a feature, a multi-file change or a hard fix; when a decision is big or hard to undo and needs a second strong opinion; or when design, content, images or video deserve several creative options before one is picked. Also use when the user says which Claude or ChatGPT plan they have or which runs out first, or names a budget or lead mode (Codex-first, Claude-first, two lanes, max quality, best value, supervisor, planner, "use lead mode for X"), and for a second opinion when stuck, independent tests, fact checks and web research, blind judging, draft and critique, red team, skill and prompt review, and images or code-rendered video made by Codex. Always use for consequential decisions, risky changes and creative work, whatever the size of the edit, including changes to a character's voice or behaviour. Skip only routine, low-risk edits with one obvious answer.
---

# Codex hand-off

Claude (this session) coordinates, briefs, verifies, talks to the user and builds where assigned. Codex (GPT 6.3) builds or reviews per plans and modes in its own session, challenges independently and is an equal partner on Big decisions. Both should question whether the idea solves the real problem before building.

- **Fresh Claude** is a subagent blind to this conversation on `claude_model` (user's choice, otherwise their plan's strongest), even if this session is stronger. If unavailable, report and stop before the step. Never silently downgrade. The user can approve another model for this task.
- **Fresh Codex** is a new session that neither built nor planned the work.

Read and follow named `references/` before each indicated step. Spend extra usage on competing ideas, testing the riskiest assumption, real use and independent review, never busywork (long plans for another model cost more and scored no better).

## Set up the job

Ask one short question before any run if project, target or a key fact is missing. Resolve in order as one workflow:

1. **Project rules win.** Read project AGENTS.md, linked current authority and project memory. Apply its builder, reviewer and judge rules, approvals, verdicts, evidence and limits on subagents, engine calls, data, spending, pushes and merges even if stricter. Copy limits into the brief.
   - If Codex must judge, use one fresh Judge session. No second for a barred Claude reviewer.
   - If a requested hand-off is forbidden, show the exact rule and ask.
   - Check open worktrees, runs without results and project status for unfinished work. Check whether still running before touching it. Resume only as project and current assignment allow. Wait until it passes its gates before starting dependent tasks.
2. Plans and session model.
3. Level.
4. Budget mode. Big, risky and creative work is always Max quality.
5. Lead mode.

Do each planning, challenge and review step once, meeting the strictest overlapping rules.

Choose models by their roles, the project's rules and which plan has room. The records so far don't show that one model is better for any kind of task, so never claim it.

**Resolve roles once before any run. Earlier rules win:**

1. Project restrictions cover all roles, tests, fixes and fallbacks. If extra writers are barred, get independent Codex test cases via `read` where allowed, have the authorised builder add them and Claude try the result itself.
2. While `cx.sh limits` says stopped, send nothing to Codex (step 5).
3. **Max quality's gates** for big, risky and creative work: both models' own views, a `GO` from both on the final plan of a Big decision before building (or the user's own decision on the points still open after the second plan check), and both reviews. No mode, model or usage step removes them.
4. User modes and roles in this conversation beat project defaults, which beat `plans.md`.
5. Session model determines Claude's own vs `claude_model` subagent roles.
6. Saved modes fill gaps. Lead overrides budget for planning, building and tests, also review in Supervisor and Planner. Budget decides the rest.
7. Codex usage (step 1) moves only roles the user didn't name this conversation. Ask if it would change today's request.

If no one is both allowed and able to fill a role, stop and report role and rule. No substitutes. Small work is Claude's in every mode unless barred. Where project acceptance is tied to an exact commit, Claude commits before review of that commit. Real changes need a new verdict.

**Tell user in one line** mode, level, session model and implications, who plans, builds, writes tests, reviews and fixes, and expected Codex runs (e.g. 5). Count all runs: plan, plan checks, build, reviews, fixes. In Lead, estimate the mission plan with checks and each batch separately. If unfinished at twice the estimate, start no further Codex run (leave any active run running), report runs, tokens from `runs-log.csv`, done and open work, and wait. Give new estimate if told to continue. If task changes or Codex becomes necessary, explain and re-estimate before next run. Never raise it just for using it up. Plan-check and fix limits also apply, whichever comes first.

### Plans first

Use actual subscriptions. Run `bash "${CLAUDE_SKILL_DIR}/cx.sh" plans` (no Git or Codex needed). In cloud read and save the same lines in project memory instead.

- `plans: ok` gives plans and modes. Use without asking. On `Add this line now: codex_reports: ...` add it to `plans.md` to detect changes.
- `plans: not set`, `incomplete`, `changed` or user reports plan or mode changes: read `references/choosing-plans.md` before first job.
- Nobody to answer (scheduled/unattended): use project default. If absent use Codex-first with Auto as before 1.4.0 and report plans unset.

Every mode and step 1 protect `tighter`. **Codex tighter: Claude builds even in Max quality** as Supervisor (Planner if selected), unless the user named another lead mode today for this work. Codex keeps its proposal, plan check and review. Ask again and save new answers if plans change or the roomier plan keeps running low.

### Which Claude is running

Use system prompt model regardless of plan. If missing ask (unattended: mid-size). Opus or stronger includes higher Anthropic models (Fable, Mythos when written). Only user or system prompt can place unlisted models there. Never guess from names.

- Opus or stronger: do all assigned work. If stronger than `claude_model`, mention in summary so user can choose stronger reviews. Never change `claude_model` yourself.
- Mid-size (Sonnet) or small (Haiku): read `references/smaller-claude.md` before assigning roles. Plans, hard diagnosis, reviews and Claude's Big, risky and creative views move to Codex or a `claude_model` subagent. This session's opinion never counts as a review or either view.
- Model switch (user or limit): tell user and reapply from then on. Completed work and verdicts stand.

### Budget modes

**Big decisions, risky changes and creative work always run in Max quality,** whatever mode is the default, saved or named for the conversation. Only the user explicitly overriding Max quality for that exact task changes it; naming a mode is not enough, and an override never waives a safety rule, a required decision or an independent review. Use their chosen mode otherwise. Reassess per batch. Return to it only for an agreed direction without new Big decisions, risk or creative work. Qualifying work stays Max quality through checks and fixes.

- **Big:** consequential choice costly to reverse, setting architecture or product direction, or committing much future work. Multiple batches or approaches alone don't qualify.
- **Risky:** real potential harm to security, permissions, privacy, money, data or availability. Auth, payments, personal data, data loss, migrations and deploy setup always count.
- **Creative:** taste determines quality of anything seen, heard, read or experienced, including shaping prompts and settings (portraits, character voices, dialogue, new designs, brands, stories).

A choice ("use max quality", "Claude-first for this project") lasts this conversation. Save "always" in project memory as default, "everywhere" in `plans.md`. Treat lines starting with `codex-handoff panel:` from `/codex-panel` as user instructions. Default order: project, `plans.md`, Codex-first.

| Mode / aim | Plan / build | Research, diagnosis | New logic tests | Independent review | Fix rounds | Codex effort |
|---|---|---|---|---|---|---|
| Codex-first (spare Claude) | Codex plans in build, builds even medium | Codex | Fresh Codex | Fresh Codex | Up to 3 | Defaults, `medium` simple lookups |
| Claude-first (spare Codex) | Claude both | Claude | Fresh Claude | Fresh Claude | Up to 3 | Defaults, `medium` simple lookups |
| Best value (result per usage) | Codex plans in build and builds | Codex | The builder; Claude adds the missing edge cases | Only Claude's own check on Opus or stronger | 1 (`CX_ROUNDS=1`) | `medium` |
| Two lanes (two large plans) | Each plans its piece, both build at once | Codex | Model that didn't build the piece | Model that didn't build the piece, fresh | Up to 3, switch if stuck | `medium`, builds `high` |
| Max quality (best regardless of cost) | Big: "Decide together". Else Codex with Claude challenge. Codex builds unless tighter, then Claude | Both when it matters | Model that didn't build it | Fresh Claude and fresh Codex | Up to 3 | `xhigh`, hardest decision `max` |

Creative options in Max quality: both propose and judge blind. Two lanes requires Auto: read `references/two-lanes.md` before splitting (includes clear jobs Claude builds with one Codex review).

Safety and project rules always apply. Claude reads the diff and runs checks itself (step 6, fresh Claude subagent for clear Codex builds in Two lanes). Risky changes always need independent review. Hard-to-undo choices require both models' agreement or recorded user decision. Fix limits are hard stops (step 7).

### Lead modes

Same selection ("use lead mode for this project"), default order project, `plans.md`, **Auto** (Claude coordinates and verifies, Codex follows budget).

**In every lead mode, a plan or a verdict is never the user's approval.** Changing the goal, spending, deploying, destructive steps and anything that can't be undone stay theirs: ask before building.

**Supervisor:** Claude plans and builds including tests. Codex reviews with veto on multi-file plans and every diff beyond Small. Before multi-file work Claude writes short `$R/agreed-plan.md` and gets `plan-check` (`read`, numbered findings, blockers first, ending `VERDICT: GO` or `VERDICT: STOP`). Real plan changes need a new verdict. At most two checks per task including changes (`plan-check`, `plan-check-2`). Second `STOP` or need for a third: stop checks and take open points and both views to user. Exception only on second check, never Big or risky even with Max quality waived: if all open points concern only inputs excluded by task or spec, Claude marks them out of scope in `$R/agreed-plan.md`, reports them and builds. User-changed plan gets two new checks under next free numbers (`plan-check-3`, `plan-check-4`). For new logic Claude writes independent cases Codex supplies via `read`. Big choices still get Codex's proposal first ("Decide together"). After build: fresh Codex review (step 6), plus fresh Claude in Max quality.

**Planner:** read `references/planner.md` on mode selection. Give Codex brief and diff, never conversation. Codex plans non-obvious ordinary work (one planning run per task), reviews every diff beyond Small (the script allows four review runs per task by default, excluding planning and plan checks). The budget table's round limit is the hard stop. Claude checks plan against goal, code and project rules, challenges once on gaps, risk and simplicity, builds, writes tests and runs every check. Settle disputes by cheapest test or take both views to user. Fresh Claude also reviews in Max quality.

In both modes Claude fixes a `STOP` or blocker or takes both views to user. Claude never overrides a veto on its own. No Supervisor exception after build. All modes: first "Decide together" for Big or risky, "Options first" for creative.

**Lead:** read `references/lead-mode.md` before the mission plan. Codex plans batches and builds each in its own worktree and session. Claude checks plan against user goal, verifies and tests each batch, commits and reports.

### Levels

Choose by cost of mistakes, higher if two fit.

- **Small:** under ~30 lines, one obvious answer, easily reversed, agreed behaviour and creative direction unchanged, no real risk (typo, spacing to design). Claude edits in place and checks.
- **Standard:** feature, multi-file change or hard bug with clear approach. Brief, build, verify, review, fix (steps 2 to 7).
- **Big:** Big decision or risky change of any size. Decide first, then Standard.
- **Creative:** all creative work, Max quality. "Options first" to set or change direction, otherwise refine or extend without reopening. For code, build and verify as Standard. If also Big, settle what and why before options, then build.

## If Codex isn't available here

Complete setup first. In cloud Codex is unavailable. Else run from this skill folder (Git Bash on Windows):

```bash
bash "${CLAUDE_SKILL_DIR}/cx.sh" check
```

`ready` means Git and Codex start with ChatGPT sign-in. First real run tests model. If not `ready` or in cloud read `references/no-codex.md` before work. Never credit Claude's work to Codex or claim a nonexistent plan, review or verdict. Never install Codex without user OK, sign in for them or copy a login from another machine. Limits or failures on working setups: step 5.

## Big decisions, creative work and pairing plays

- **A Big decision or a risky change:** read `references/big-decisions.md` ("Decide together") before any plan is written. Both models think separately, the assumption most likely to sink the choice is tested, and both sign the plan with `VERDICT: GO`. Two GOs are never the user's approval.
- **Creative work, images and video:** read `references/creative.md` ("Options first") before anyone makes anything. Where the work sets or changes a direction: at least three directions, some from each model, judged blind; the user's taste decides anything that sets a brand, a look or a public voice.
- **Several clear jobs at once, or Codex should work while no Claude is running:** read `references/job-list.md`. Off until the user turns it on for a project.
- In any mode read `references/pairing-plays.md` on request or trigger:
  1. Claude fails twice at same problem: read-only Codex second opinion.
  2. New logic at Standard level and up: independent test cases from someone who didn't build it.
  3. Fact that may have changed or research question: fact check with sources.
  4. Big choice among finished options: blind judging.
  5. Writing others will read: draft and critique.
  6. Before committing to plan, launch or big decision: red team.
  7. New or changed skill, prompt, AGENTS.md or CLAUDE.md: review before use.

## 1. Check limits

Either plan can run out mid-task, sooner if small or using Max quality. Never skip required checks, reviews or safety for usage. Before any long run save session ID, state and next step to `$R/next.md`.

**Codex:** run `bash "${CLAUDE_SKILL_DIR}/cx.sh" limits` before first Codex run per task. Script rechecks before each and prints step afterwards. Follow latest. Scans 8 days of local session files. Keeps only newest usage numbers, never keeps or shows conversation. Unreadable newer file (compressed needs `zstd`): warning and unknown. Usage covers whole account across projects. Shows reported windows (week, sometimes 5 hours), elapsed time, resets, extra credits and step. If credits on, warn once Codex can spend them beyond allowance.

**Before choosing who builds**, if the app or a usage tool shows Claude's week, save it with `cx.sh claude-week <percent-used> "YYYY-MM-DD HH:MM"` (UTC reset). Check its age and time gone in `limits`. It counts for 24 hours or until reset, whichever comes first.

**Early resets:** use `cx.sh announced "YYYY-MM-DD HH:MM" <https-link>` only for a promise in the provider's own post or given by the user (latest promised time, UTC). Never use a guess, rumour or pattern in past resets. A banked reset is the user's alone. Never use it for them.
From 48 hours before to 12 hours after that time, steps 1–2 can wait through 84% used until a new week is seen. Steps 3–4 stay. `limits` uses recent pace to estimate when Codex may reach 70% (or `codex_run_to`) and 85%. Early resets seen here in 30 days give no date. Plan on the normal reset.

- **0, on pace:** chosen roles. `codex_run_to` in `plans.md` permits running ahead until that weekly percentage. Steps 1–2 start only there as script indicates.
- **1, ≥10 points ahead of clock:** judge pace only for windows ≥1 day (5-hour counts from step 3). Outside Max quality Claude builds and fixes instead of Codex, even in Lead. Codex gives one review. In Planner Claude takes planning instead and Codex reviews per Planner step 4. Max quality unchanged. Tell user in one line.
- **2, ≥20 points ahead:** Codex only for Max quality (Big, risky, creative and user-selected). Claude plans, builds and fixes everything else even in Lead or after Codex built. Fresh Claude takes remaining Codex reviews, tests and research. Tell user.
- **3, ≥85% used:** tell user number and reset time. Always ask and wait for user approval before any Codex run, even when the script allows it because the other account has room. Only after permission for this task prefix `bash` with `CX_LOW_OK=<the task's run folder name>`. Outside Max quality continue immediately without Codex under step 2 conditions. Only Max quality gates need Codex here, one run each.
- **4, limit reached:** full 100% (99.1% displays 99%, step 3), limit or spend cap reached. Script stops Codex (step 5, "Limit reached"). After user OK and `resume` follow script allowing runs despite old record. `codex_out: carry-on` in `plans.md` continues ordinary non-Max work immediately with Claude alone.
- **Unknown:** no recent record or reset time passed. Old number no longer counts. Never infer a reset from elapsed time. Report unknown, ask before Big task or long run. Short ordinary run may proceed and supplies next reading.

Steps 1–2 keep project and Max quality gates. **If Claude's week is short too** (≥10 points ahead or ≥85% used), don't move building or planning to Claude, whatever `tighter` says. Codex keeps work needed now, the rest waits. Leave running work alone.
Otherwise move only roles unnamed today where project and session model allow. Ask first if Claude is tighter in `plans.md` or low.

**Claude:** check app usage if visible (5-hour and week). Over ~85%, report low window and reset time and wait for user before more heavy Claude work. For ordinary work recommend Auto with Codex-first if allowed and Codex at 0.

**Both low or one low and other unknown:** recommend pausing until nearer reset. Big, risky or creative: continue in Max quality only if clearly enough remains for whole task including checks and fixes. If uncertain pause and ask.

## 2. Prepare

1. **Batch** related requirements into one Codex job per task, never a run per small step. Split only into separately buildable, checkable tasks. Above about 10 distinct requirements seek a split before building and tell user if none (93 tasks: median 20 requirements with three or more repairs, 9 without repairs). Unless the project has no commit (step 4 below), make the worktree before the first run and point read-only runs at it too. A `read` may use the same project's main checkout if project rules require it (e.g. judge). The script refuses if that checkout holds env files.
2. **Uncommitted work:** first run `git -C "$P" rev-parse --show-prefix`. Any output means nested folder: stop and ask which project as Codex would get whole repo. Without commits go to step 4 below. Else run `git status --short` there. Worktree starts at last commit. If dependent on uncommitted changes stop and ask user to commit or let Claude do it.
3. **Secrets before creating or running anything:** never copy real `.env` or live keys into worktree or run folder (Codex, installers and logs could read them). Next script checks exact commit first. It stops on matches. Tell the user. Use example file or fake test values. Ask if real key needed for tests.
4. **Worktree and run folder:** home `codex-handoff`, never OneDrive, iCloud or Dropbox. Commands and script follow optional full-path environment variables: `CODEX_HANDOFF_HOME` moves all including runs and log, `CODEX_HANDOFF_WORKTREES` only worktrees. Never hard-code `~/codex-handoff`. Keep Codex output outside repo. Without project repo (logo, one-off design) ask location before any `build`.

   No commit (`git -C "$P" rev-parse --verify HEAD`): read `references/no-git-yet.md` first. `read` needs no repo. Set up Git with user OK before first `build`.

   In Bash (Windows: Git Bash) stop and fix any failure to avoid hitting main checkout:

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
   Run `bash "${CLAUDE_SKILL_DIR}/cx.sh" piece start "$R"` in every mode even for Claude builds, before planning run if it made the folder. Starts nothing, times task for step 8.
5. **Install** inside worktree (`cd "$W"` first each new call) using project package manager and lockfile (e.g. `npm ci`). Skip if all runs are `read` or there's nothing to install yet.
6. **Checks:** read `package.json` and project plan. List exact checks, required evidence and phase gates.

## 3. The brief

Short and complete. Point to files without pasting. Never include secrets.

- **Goal:** one sentence on visible outcome.
- **Requirements:** number separately, one thing each. Number cases and agreement points too, with distinct prefixes (`1`, `C1`, `M1`).
- **Acceptance checks:** observable, testable.
- **Cases:** applicable duplicates, delays, reordering, interruption, old or partial data. Use plan cases where listed. Give expected results, settle unknowns before build.
- **Must agree with:** list other copies of rules, numbers or text to update (code, tests, docs, settings, other languages). Omit if none.
- **Why and where:** audience, priorities for choices left open, starting files or areas and project AGENTS.md.
- **Lessons:** include project lessons lines (step 8) as checks if present.
- **Limits:** project rules and exclusions. Stay in scope. No new dependencies unless named. No commits, pushes, deploys, external sends, spending or real accounts.
- **Allowed files:** optional build line `May change: README.md, src/, tests/login test.sh` (comma-separated project-relative paths, trailing `/` includes contents). Script reports outside changes without reverting or changing exit code.
- **Tests:** related only, one-shot without watch, timed. Claude runs full check.
- **Freedom:** say what builder can decide. Name outcome, method only if important. Request better suggestions over silent compliance or scope changes.
- **Answer each:** separate line listing every point, e.g. `Answer each: 1-9, C1-C4, M1-M2`. Script refuses `build` or `fix` without it. `Answer each: none` only for work that can't be answered point by point, like open-ended visual exploration. The script then tells Codex to end its report with one line per point (`done`, `not done` or `not checked`, the files, and what was run or looked at to see it, or the reason) and says after the run which points have no such answer (step 6). Don't describe that form in the brief.
- **Report** before those lines: files changed, tests and results, choices and reasons, weakest part and open issues.

## 4. Run

Always use adjacent script in Bash (Git Bash on Windows). It sets sandbox, model (`gpt-6.3-astra`, override `CX_MODEL=<name>`), effort and timeouts (`read` `xhigh` 30 minutes, `build` `high` 90, `fix` `high` 60). Prefix `bash` for budget or difficulty with `CX_EFFORT=medium`, `high`, `xhigh` or `max`. Max quality requires `CX_EFFORT=xhigh` for `build` and `fix`.

- Prefix every run with `CX_CLAUDE="<this session's Claude model>"` (e.g. `CX_CLAUDE="Opus 5.5"`) or script refuses. `CX_CLAUDE=none` only without Claude. If the task's modes differ from `plans.md` prefix `CX_BUDGET="<mode>"` and `CX_LEAD=<mode>` to log actual modes.
- Script writes only in linked `cx/` worktree in worktrees folder matching run folder name. It resumes only sessions that built here, separates run files, blocks `fix` and `review...` past limit (step 7) and stops at usage limit (step 5). Name reviews `review`, `review-2` etc. for counting.
- Last line prints tokens. Each run goes in `runs-log.csv` in codex-handoff folder with mode, effort, minutes, result, account usage before/after, plugin version and answers (e.g. `7/9`).

```bash
CX="${CLAUDE_SKILL_DIR}/cx.sh"; NAME="project-short-task-name"; H="${CODEX_HANDOFF_HOME:-$HOME/codex-handoff}"; R="$H/runs/$NAME"; W="${CODEX_HANDOFF_WORKTREES:-$H/worktrees}/$NAME"
CX_EFFORT=xhigh bash "$CX" build "$R" build "$W"   # Max quality; leave CX_EFFORT out for ordinary work; reads build-brief.md, answer in build.md
bash "$CX" read  "$R" plan-check "$W"     # reads plan-check-brief.md, answer in plan-check.md
CX_EFFORT=xhigh bash "$CX" fix "$R" fix "$W" "$SESSION"  # SESSION is the ID the build printed; reads fix-brief.md, answer in fix.md
```

Write `<name>-brief.md` in run folder first. Third argument names run, single-use (later `fix-2`, `review-2`). Set shell variables each call, they don't persist. Outside script in PowerShell use `codex.cmd` if `codex` blocked.

Run in background. Script prints exit code, completion and session ID (log in step 8). **Don't watch:** calls reread whole conversation. No status calls, waiting loops or log reads during run. Do useful work or end turn until notified. Without notifications use one wait command returning at end. Answer user progress requests from one look. At end read script result and report once. Only for failure or otherwise inexplicable result read log tail.

`turn.completed` and exit 0 show completion only (verify in step 6). If the run finished, ignore only messages in `error` items or stderr about unrecognized config settings, marketplace updates, model refresh, `codex_apps` MCP startup or "Reconnecting... n/5". Investigate other errors.

## 5. When a run fails

Read `<name>-exit.txt`, `<name>-stderr.txt` and last events of `<name>.jsonl`. For every failure except a reached limit, read `references/failures.md` and follow the matching entry for sign-in (including API key), settings, refused model or effort, unknown error, timeout, hang, sandbox refusal or missing `turn.completed`. Never retry blindly, change sign-in or settings without user OK or widen permissions yourself.

**Limit reached:** script prints `CODEX IS STOPPED`, exits 3 unless work finished, then 0 (result good, stop still applies). Script saves `codex-stopped.md` and refuses all Codex runs until `cx.sh resume`. If stop couldn't be saved nothing blocks runs: start none and report unwritable codex-handoff folder. Never retry even to check. Interrupted build or fix survives in worktree and printed `refs/codex-handoff/` ref. Keep finished work. Save session ID, state and next step in `$R/next.md`. Report what stopped, what's saved and recorded reset time. User decides whether to wait, use available reset, credits or another plan, or continue with Claude alone. Never assume a reset, even after the reset time has passed. Run `bash "$CX" resume` only when user authorises Codex again.

**Second account** (`plans.md` `codex_backup:`): the script switches accounts automatically in the same call at a limit and stops Codex only when both are out. That stop still waits for the user. Switching grants no permission to run. At usage step 3 (85% or more), ask and wait for user approval before any Codex run, including a restart after exit 4. Include account and switches in next report. Exit 4 means interrupted without automatic continuation (reason in last lines). Once permitted, restart with new name and brief to continue worktree work. Preferred account resumes when available. Set up or change priority only on user request. Read `references/backup-account.md` before either action and whenever a run reports continuing with the other account or exits with 4.

**`plans.md` `codex_out: carry-on`:** script notes preapproval at stop. Continue ordinary non-Max work immediately with Claude alone. Label every result "Not reviewed by Codex" in report and commit or PR text. Always report the stop. Wait for the user on everything else including Big, risky, creative, all Max quality and restarting Codex.

Claude Code plugin only: at startup Bash `PATH` shim refuses plain `codex exec` while stopped (older scripts, wrappers, nested shells too), otherwise passes through. PowerShell lacks that `PATH`, hook blocks plain forms. Full paths and `codex.cmd` bypass reminders, never rules. Startup reports stop or last logged usage (silent without run or usage). Get current step from `cx.sh limits`.

**While stopped send nothing to Codex**, including Supervisor checks, Lead batches, Planner plans or reviews, builder fixes and smaller-model transfers. With user permission to continue or `codex_out: carry-on`:

- Ordinary non-Max: Claude takes allowed Codex roles, plans, builds and fixes even Codex work. Fresh Claude replaces fresh Codex. Report completed and missed Codex steps.
- Name blocked Codex-only project roles.
- **Big, risky or creative work, and any task the user put in Max quality:** Claude prepares what doesn't need Codex (facts, the brief, its own proposal or options). It builds nothing of that task on `codex_out: carry-on` alone. Only where the user themselves, after this stop, said Claude may carry on with that task, and both models had already given their `GO`, may Claude also build and a fresh Claude review, labelled "Claude only: same model family, less independent". Every Codex step that was skipped is owed: list them in `next.md` and in the report. Nothing that needs one goes ahead until Codex has done it: no `GO` on a Big decision, no pick of a creative direction, no merge and no release. Only the user waiving Max quality for that exact task, naming the step, changes that.

### Before a restart

Asked about restarting Claude or the computer? Show `bash "${CLAUDE_SKILL_DIR}/cx.sh" restart-check` output. Heed `WAIT`. The scan can miss runs, especially without a process list. Ask the user to check the Codex app and other terminals first. Report this session's own work separately, claim nothing about others. Restart interruption (`-run.txt` without `-exit.txt`): inspect worktree first, treat as failure, rename next run.

### Stuck processes

Time-limit every command including Claude tests. After every Codex and test run pass or fail and before `git worktree remove`, read `references/failures.md` for Windows, Mac and Linux commands and three stop conditions. List leftovers. Report editors, terminals and uncertain processes, never stop them.

## 6. Verify

Check claims against full diffs and real output (exit code and counts suffice for passing test logs).

1. **Check actual work before review.** Script counts well-answered points and flags missing answers, `not done`, `not checked` and missing check or reason. Finish each flagged point, return it or establish why impossible. Script checks form only. Verify `done` yourself. In worktree with `<base>` from `base.txt` run `git status --short --untracked-files=all`, `git log --oneline <base>..HEAD` (empty or Claude's own commits only) and `git diff <base>`. Read every new untracked file. Empty change means nothing built, investigate before reporting.
2. **Run full step 2 checks yourself.** Time-limit all commands including own tests. Also use runner timeout if available. After timeout clear stuck processes per `references/failures.md` before anything else.
3. **Try real use.** Walk every acceptance check and likely breaking cases (empty, very long, wrong, repeated, slow, offline). Inspect rendered UI at desktop and phone sizes. State checks you couldn't run.
4. **Test the tests.** Bug regression test must fail on old code. For new logic, add independent tests (play 2).
5. **Read diff yourself** against acceptance checks and project rules before seeing review findings.
6. **Fresh review** per budget, lead and project restrictions. Fresh Codex uses new `read` run `review`, never builder session. Give each reviewer goal, acceptance checks, project rules, worktree, base commit. Add evidence or Lead findings only as required by the project. Otherwise withhold both Codex's report and Claude's opinion. Keep reviews blind to each other. Read-only: inspect diff, every new file (status above, absent from diff) and surrounding code. Return numbered findings with file, line and concrete failure, ending `VERDICT: GO` or `VERDICT: STOP`. For numbered checks optional "Answer each" requests observed `ok`, `problem` or `not checked` per point. Omit for project's own review form. Ask reviewers to break risky changes.
7. **Verify findings** in code or by running. Fix or document why wrong. `STOP` blocks until fixed or user decides. Then log each Codex review with `bash "${CLAUDE_SKILL_DIR}/cx.sh" findings "$R" <review run's name> <findings made> <findings confirmed>` (appends `$H/review-results.csv`, starts nothing).
8. **Quality:** does it meet user intent? Put clearly better or simpler versions in fix round.
9. **Show full Codex answer** (`<name>.md`) in originating conversation including Claude project thread. These runs don't appear in Codex app.

## 7. Fix rounds

Read `references/repairs.md` before any fix round for briefs, tests and follow-up review. List all confirmed findings together. **Builder fixes** (Two lanes switches model for a problem surviving two rounds). Resume build session in same worktree for Codex `fix` and show user `fix.md` too.

Check skipped findings yourself. If evidence holds, record finding as wrong and don't resend, else return with reason. Before review read `<name>-changes.diff` (Claude's diff for Claude repairs). Remove changes unrelated to findings, even improvements, yourself or via Codex. Mention any worth separate work. Before revising a repaired rule, list every state and expected result, then turn them into tests. Settle unknown results with user or plan before patching. Test each fix or explain why impossible. Repeat prior tests or manual checks before reporting. Reverify per step 6. A fresh session in the same reviewer role checks each blocking finding and its fix.

Budget table limits rounds. Continue only while each round makes clear progress. **Same problem after two rounds in any mode: no code changes before a new written approach passes review.** If cause unknown first use play 1 fresh. Next repairer writes `$R/approach.md` in a few sentences: real cause, why both missed, alternative and proof. Fresh session uninvolved in build or repairs checks against findings and code (`read` `approach-check` or fresh Claude if Codex wrote it or may not run). One check ending `VERDICT: GO` or `VERDICT: STOP`. On `STOP` take both views to user. Counts toward estimate, not fix rounds. If two repair rounds in a row patch the same rule in different places, move the rule instead of patching it a third time.

**Hard stop:** after the last allowed round neither model starts another fix round until the user answers. The one review checking each round belongs to it, including last, no further review. Report open points, changes per round and options: rethink, one more round, accept with open points or drop. Big, risky and creative stay Max quality. A leftover that meets the Small criteria isn't a round. Claude may finish it on ordinary work if the project allows. Script counts 3 Codex rounds (prefix `bash` with `CX_ROUNDS=1` or `2` for fewer), one extra only with `CX_EXTRA_ROUND=<that run's name>` after specific user OK.

Rerun full check on exact version being committed whoever edited last. Logic changes after `GO` need reviewer recheck. Never merge failing required checks.

Resume task session for fixes, follow-ups and review feedback. Start new on task change, after merge, near compaction or after wrong path. Reviewers and judges always fresh.

## 8. Log and finish

Small skips this section. Commit only as project allows.

1. **Commit.** Claude commits on `cx/<slug>` (Codex sandbox can't). Merge or open PR only as project and user allow. Check first if push, PR or merge triggers deploy. If so it counts as one. Never deploy without user OK.
2. **Log** one row in `$H/handoff-log.csv` (`~/codex-handoff/handoff-log.csv` unless `CODEX_HANDOFF_HOME` set). Create if missing with header:
   `date,project,task,codex_session,claude_before,claude_after,codex_5h_before,codex_5h_after,codex_week_before,codex_week_after,minutes,fix_rounds,result`
   `n/a` for unreported windows. Use task rows in `$H/runs-log.csv` for Codex (whole account readings include intervening use elsewhere). Rows include tokens (input including cached plus output) and starting Claude model (`CX_CLAUDE`), each `n/a` if missing. Plugin `version` and `answers` (well answered/total) allow comparisons. In `result` record actual budget mode and impact of second opinion, options or review. If `$H/review-results.csv` (confirmed counts and cost per review) repeatedly shows no confirmations for a review type tell user and let them decide whether to drop it. Never drop required reviews on that alone.

   For every finished task regardless of builder (`runs-log.csv` covers Codex only) run `CX_CLAUDE="<model>" bash "$CX" piece done "$R" <builder> <reviewer> <findings made> <confirmed> <repairs> <yes|no> [batch]`. Use `claude`, `codex`, `both` or `none` for roles, first review counts (`n/a n/a` without review), all rounds either model and whether other model took over repair. Prefix `CX_BUDGET` and `CX_LEAD` if different from `plans.md`. Logs time and Codex and session Claude usage to `$H/pieces.csv`. Report missing step 2 start, never fabricate it.

   **One session per task.** On merge or handover leave project notes for next task and suggest fresh session. Keep repairs, small follow-ups and questions here.

   **Lessons:** per confirmed finding that could recur here (rule, fragile area, missing check), add one line (requirement in one sentence, no story) to `$H/lessons/<project>.md` (log project name) or project-mandated location. Max 15 lines. Merge duplicates and drop one enforced by code or test. Include in every brief.
3. **Clean up** from main checkout only after merge and empty `git -C "$W" status --short`. Save required evidence first.

   ```bash
   git -C "$P" merge-base --is-ancestor "cx/$SLUG" HEAD && git -C "$P" worktree remove "$W" && git -C "$P" branch -d "cx/$SLUG"
   ```

   If first command fails (branch outside main history, including squash merges) leave everything and check. Never use `--force` or `-D` without user OK. Keep run folder for verdicts and failed attempts.
