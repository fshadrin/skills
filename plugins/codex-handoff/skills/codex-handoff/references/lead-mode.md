# Lead mode

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

**Lead:**
1. Codex's mission plan is a `read` run named `plan`: batches of work, each with its acceptance checks. Its answer is saved as `$R/plan.md`. For a Big mission this is also Codex's half of "Decide together", so Claude writes its own view before opening it.
2. Claude checks the plan against the user's goal and the project's rules, and challenges it once: what is missing, what is riskiest, what is simpler. Anything that changes the goal or can't be undone goes to the user before building.
3. Codex builds each batch with steps 2 to 7, one worktree and one **new** session per batch, with the brief pointing to the approved plan. A new worktree starts from the main checkout's current commit, so a batch that depends on an earlier one waits until that one is merged there.
4. Claude verifies each batch, commits, reports and ships. Deploys still need the user's OK. Check limits (step 1) before every batch.
