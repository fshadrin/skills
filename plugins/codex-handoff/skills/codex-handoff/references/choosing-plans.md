# Choosing the plans and modes

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

- **`plans: not set`, `incomplete` or `changed`:** ask once, in one message, before the first job: which Claude plan they have, which ChatGPT plan (the script prints the name Codex reports), and which of the two usually runs out first. Take plan names from the user and the script. Never state a plan's allowance or price from memory: they change. Then show the row of the table below that fits, recommend its first entry and let them choose. Save the answers as `plans.md` in the codex-handoff folder, every line exactly once, and tell them they can change it any time by saying so ("Codex runs out first now", "I upgraded my Claude plan"):

  ```
  claude_plan: <the name the user gave>
  claude_model: <the Claude model the user wants for reviews and big decisions; if they name none, the strongest the plan offers: the top of `/model` or of the subagent model list>
  chatgpt_plan: <the name, or none>
  codex_reports: <the plan name the script printed; if it printed none yet, leave the line out and add it when the script asks for it>
  tighter: codex | claude | neither | unknown
  budget: Codex-first | Claude-first | Best value | Two lanes | Max quality
  lead: Auto | Supervisor | Planner | Lead
  codex_out: ask | carry-on
  codex_run_to: <a whole number from 1 to 84>
  clear_jobs: claude | codex
  codex_backup: <full path of a second Codex folder>
  codex_first: main | backup
  ```

  `codex_out` is optional and says what happens to ordinary work when Codex's limit is reached. With `ask`, or without the line, everything waits for the user. With `carry-on`, ordinary work that is not in Max quality goes on with Claude alone and is marked "Not reviewed by Codex"; Big, risky and creative work, and any task in Max quality, still waits. The line counts only when it is there exactly once. Save `carry-on` only when the user chose it in their own words.

  `codex_run_to` is optional. It sets the percentage of its week up to which Codex may run ahead of pace. Below it, steps 1 and 2 don't apply. It fits when Claude's week runs out faster than Codex's. Offer about 70, so that enough is left to review risky work, and say that Codex can then be used up before its week ends. Removing the line restores normal pace unless a provider promise saved with `cx.sh announced` is in effect. That allows running ahead through 84%. Steps 3 and 4 never change. Never count on an early reset.

  `clear_jobs` is optional and used only in Two lanes: who builds a clear job. Without the line it is Claude. `codex` moves these jobs to Codex to spare Claude's usage; `references/two-lanes.md` says how.

  Save either line only when the user asked to spare Claude or to use more of Codex, and tell them how to undo it.

  `codex_backup` is optional too: a second ChatGPT account of the user's own that takes over when the first one's limit is reached. `codex_first: backup` has runs use that second account first, and the main one when it is out. Leave both lines out unless the user asks for it, and follow `references/backup-account.md` before saving it.

| The user has | Recommend | Also fits |
|---|---|---|
| Both plans, and ChatGPT runs out first (`tighter: codex`) | Claude-first with Planner: Codex plans what isn't obvious and reviews, Claude builds and tests | Claude-first with Supervisor, which spends less Codex: Claude plans too, and Codex checks the plan and reviews. Max quality for everything, if the Claude plan rarely runs out |
| Both plans, and Claude runs out first (`tighter: claude`) | Codex-first with Auto: Codex plans and builds, Claude briefs and verifies | Best value. Lead for a long project |
| Two large plans, and the user wants both used well (`tighter: codex` or `neither`) | Two lanes with Auto: both build separate pieces at the same time, and the model that didn't build reviews. With `tighter: codex`, Claude also builds the big and risky work | Claude-first with Planner, when the work can't be cut into separate pieces |
| Both plans, and neither runs out (`neither`), or they can't say yet (`unknown`) | Codex-first with Auto. With `unknown`, look at `runs-log.csv` after a week of use and ask again | Max quality for everything |
| A Claude plan only (`chatgpt_plan: none`) | "If Codex isn't available here" applies to every job | |
