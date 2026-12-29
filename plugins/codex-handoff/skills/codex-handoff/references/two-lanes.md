# Two lanes: Claude and Codex build side by side

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

For a user with a large Claude plan and a large ChatGPT plan. Both models build at the same time, each on its own piece, and the one that didn't build a piece reviews it. The aim is more finished work per week, not more agents. Project rules still decide who may build what, and a project's own split between the models, its limit on pieces at once and its stricter review limits all win over this file.

It works with the lead mode **Auto**. Supervisor, Planner and Lead name one builder, so with them there is only one lane: say so and ask which one the user means. Big, risky and creative work leaves the lanes and runs in Max quality.

## 1. Cut the work into pieces

- **A piece** is a task of its own (step 2) that can be built, checked and merged without waiting for another open piece. Two open pieces never change the same files. Where they meet (an interface, a data format, a shared rule), that part is agreed and written down first, and both briefs point to it.
- **If the work can't be cut like that,** use one lane: Claude builds, Codex reviews. Two builders on one tangled change cost more than one.
- **Small work** isn't a piece. Claude does it.

| Claude's lane | Codex's lane |
|---|---|
| Pieces that need this conversation or the user's wishes | Pieces a brief can describe completely, with checks the builder can run in its worktree |
| Joining the pieces, and anything seen or tried only on this computer (a window, a game, a device) | Long, clear jobs: many similar files, a data change, a script, a test suite |
| Pieces that touch many parts of the project at once | Research with sources, and independent test cases |

When a piece fits both, give it to the lane that is free.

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

With `tighter: claude` this mode is the wrong choice: recommend Codex-first. Claude's own usage isn't visible to the script. When the app shows it is low, close Claude's lane first and keep Claude for briefs, checks and joining.

## 4. Fresh, short sessions

Every model reads its whole conversation again at each turn, so a long one gets dearer with every step. In one measured week of heavy Codex use, about 70% of the cost was such re-reading, and a turn in a session with over 200,000 tokens of context cost about twice as much or more than one under 100,000.

- One session per piece. Its repairs stay in it (step 7). The next piece starts a new one, with a brief that points to files.
- No long-lived manager chat that watches the others. What the next session needs goes into the project's own notes or `$R/next.md`.
- Don't ask a running job how it is doing. Its report comes at the end.

## 5. Review and repairs

- **One fresh review per piece, by the model that didn't build it** (step 6). Codex reviews at `medium` effort. Risky pieces are in Max quality and get both reviews.
- **Repairs belong to the builder,** as in step 7, until the same problem has survived two rounds.
- **Then the other model takes over that problem.** It starts fresh from the goal, the diff, the open findings and what the two rounds tried, and writes the new approach that step 7 asks for. A fresh session of the builder's model checks that approach before any code changes. If Codex built, Claude makes this repair. If Claude built, a `read` run named `approach` gives Codex's approach, and Codex makes the repair as a new `build` run named `takeover` in the same worktree, after Claude commits. The script doesn't count that run as a fix round, so count it yourself. A fresh session of the model that didn't make this repair checks it.
- **Still not right after that:** the hard stop of step 7. Tell the user, and offer a simpler version of the piece or leaving it out.

## 6. End each batch with something the user can open

A batch is the few pieces that together change something the user can see or use. Claude joins them into one version, runs the full checks once on it, opens it as the user would, and says how to try it. Only then does the next batch start. If a batch would end only in tools, tests or plans, tell the user before starting it.

Record each piece as step 8 says, with the batch's name as the last word, so that the pieces of one batch can be found together. Its Claude figure is only right for a session that worked on one piece at a time; the script marks the others as shared.

Report per batch, in a few lines: what they can open now, what is still open, how many Codex runs it took, and Codex's week before and after.
