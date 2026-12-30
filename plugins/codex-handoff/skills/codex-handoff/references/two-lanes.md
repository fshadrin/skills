# Two lanes: Claude and Codex build side by side

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

For a user with a large Claude plan and a large ChatGPT plan. Both models build at the same time, each on its own piece, and the one that didn't build a piece reviews it. The aim is more finished work per week, not more agents. Project rules still decide who may build what, and a project's own split between the models, its limit on pieces at once and its stricter review limits all win over this file.

It works with the lead mode **Auto**. Supervisor, Planner and Lead name one builder, so with them there is only one lane: say so and ask which one the user means. Big, risky and creative work leaves the lanes and runs in Max quality.

## 1. Cut the work into pieces

- **A piece** is a task of its own (step 2) that can be built, checked and merged without waiting for another open piece. Two open pieces never change the same files. Where they meet (an interface, a data format, a shared rule), that part is agreed and written down first, and both briefs point to it.
- **If the work can't be cut like that,** use one lane: Claude builds, Codex reviews. Two builders on one tangled change cost more than one.
- **Small work** isn't a piece. Claude does it.
- **A clear job stays whole,** and one model builds it alone: Claude, or Codex where the user chose that. See "Clear jobs" below.

| Claude's lane | Codex's lane |
|---|---|
| Pieces that need this conversation or the user's wishes | Pieces a brief can describe completely, with checks the builder can run in its worktree |
| Joining the pieces, and anything seen or tried only on this computer (a window, a game, a device) | Long, repetitive jobs: many similar files, a data change, a script, a test suite |
| Pieces that touch many parts of the project at once | Research with sources, and independent test cases |

When a piece fits both, give it to the lane that is free.

### Clear jobs

A job is clear only when all five answers are yes. **With any no or doubt, it isn't clear,** and the rest of this file applies.

1. Is what it must do written down (a spec, an issue, the user's own words), so that Claude doesn't have to guess or ask about a rule that matters?
2. Can checks that run on this computer show whether it is right: tests, a comparison, a known output? "Looks good" or "feels right" is no such check.
3. Can one Claude session finish it, tests included? As a starting number: up to about 1,000 changed lines.
4. Is it neither big, risky nor creative, as `SKILL.md` defines those?
5. Is the cause known, if it is a repair?

Say in one line that you treat the job as clear. Claude builds it, unless `plans.md` says `clear_jobs: codex` or the user says so ("Codex builds it" below). Then:

- Claude builds it whole, tests included. No plan run, no separate run for test cases, and no cutting to fill Codex's lane.
- One review by Codex on the finished diff (section 5).
- If a question turns up on the way that would change one of the answers, the job stops being clear: say so and go on with the rest of this file.
- Record it as step 8 says, with `clear-job` as the last word, so that these jobs can be compared with the others.

**Codex builds it,** to spare Claude's usage, when all of this holds: `cx.sh limits` says step 0, a brief can describe the job completely without this conversation, and its checks run in Codex's worktree without a window or a device. Otherwise Claude builds it as above. Small work stays Claude's. Then:

- One brief, one `build` run for the whole job, tests included. No plan run.
- Don't watch it, ask it how it is doing or read its log. Claude reads its report when it ends.
- One check by a fresh Claude subagent that gets the goal, the diff and the commands, and nothing of this conversation. It must **run** things: the project's tests, and a few cases of its own that the brief implies and the tests leave out. Reading the diff is not enough. It answers with its findings only. This is the independent review, and it also stands for step 6's own reading of the diff. No Codex review.
- Codex repairs the confirmed findings in one round, and the same subagent runs the failed cases again. A problem that is still there goes to Claude, and the job no longer counts as clear.
- Record it as step 8 says, with `clear-job` as the last word: `pieces.csv` names the builder.

Whether this saves Claude usage isn't proven. It can only do so if Claude's part stays this short.

Codex's lane stays open for work beside it: another job that would otherwise wait, or a long one with many similar files.

Why: in one test (one run each, about 1,000 lines from an exact spec) Claude alone, two lanes, and Claude with Codex's plan and reviews passed all the same hidden checks, in 10, 22 and 39 minutes. Two lanes cost 46% more in Claude usage than Claude alone (at list prices), plus 1.35 million Codex tokens. The reviews still found real faults, nearly all of them in the first round.

## 2. How much at once

- Begin with one piece in each lane. Add a second piece to a lane only when the first ones came back clean and joined without trouble. More than three open pieces needs the user's word.
- **Finished work waiting for a review or a merge comes before a new piece,** in both lanes.
- One heavy job at a time on the computer (a full build, a full test suite, an engine).

## 3. Codex's pace decides its lane

Read `cx.sh limits` before every new piece for Codex:

- **Step 0:** the lane is open.
- **Step 1:** no new pieces for Codex. A running one finishes, Claude does its repairs, and Codex keeps reviewing.
- **Step 2 and up:** as in step 1 of the skill. The work goes on in Claude's lane.
- **Step unknown:** ask before opening the lane for a long run.

If step 1 or 2 says Claude's week is short too, leave running work alone and keep necessary work with Codex. Let other work wait without moving building or planning to Claude.

With `tighter: claude` this mode is the wrong choice: recommend Codex-first. When Claude's own week is low, close Claude's lane first and keep Claude for briefs, checks and joining.

## 4. Fresh, short sessions

Every model reads its whole conversation again at each turn, so a long one gets dearer with every step. In one measured week of heavy Codex use, about 70% of the cost was such re-reading, and a turn in a session with over 200,000 tokens of context cost about twice as much or more than one under 100,000.

- One session per piece. Its repairs stay in it (step 7). The next piece starts a new one, with a brief that points to files.
- No long-lived manager chat that watches the others. What the next session needs goes into the project's own notes or `$R/next.md`.
- Don't ask a running job how it is doing. Its report comes at the end.

## 5. Review and repairs

- **One fresh review per piece, by the model that didn't build it** (step 6). Codex reviews at `medium` effort. Risky pieces are in Max quality and get both reviews.
- **After the repairs of a clear job,** and only there, this replaces step 7's check after every round: a second review runs only if a repair changed how the job works for normal use. For the rest, Claude adds a test for each confirmed finding that fails without the repair, and says in the report that no one reviewed the repairs. A finding about input that nobody would give is fixed only if that is cheap; otherwise it is reported as open.
- **Repairs belong to the builder,** as in step 7, until the same problem has survived two rounds.
- **Then the other model takes over that problem.** It starts fresh from the goal, the diff, the open findings and what the two rounds tried, and writes the new approach that step 7 asks for. A fresh session of the builder's model checks that approach before any code changes. If Codex built, Claude makes this repair. If Claude built, a `read` run named `approach` gives Codex's approach, and Codex makes the repair as a new `build` run named `takeover` in the same worktree, after Claude commits. The script doesn't count that run as a fix round, so count it yourself. A fresh session of the model that didn't make this repair checks it.
- **Still not right after that:** the hard stop of step 7. Tell the user, and offer a simpler version of the piece or leaving it out.

## 6. End each batch with something the user can open

A batch is the few pieces that together change something the user can see or use. Claude joins them into one version, runs the full checks once on it, opens it as the user would, and says how to try it. Only then does the next batch start. If a batch would end only in tools, tests or plans, tell the user before starting it.

Record each piece as step 8 says, with the batch's name as the last word, so that the pieces of one batch can be found together. Its Claude figure is only right for a session that worked on one piece at a time; the script marks the others as shared.

Report per batch, in a few lines: what they can open now, what is still open, how many Codex runs it took, and Codex's week before and after.
