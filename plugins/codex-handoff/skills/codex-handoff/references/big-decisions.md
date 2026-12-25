# Decide together (Big decisions and risky changes)

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

1. **Think separately.** Send Codex a `read` run named `plan` with the goal, the facts, the limits and the criteria. Don't hint at what Claude prefers, and invite it to challenge the goal as stated. While it runs, Claude writes its own view in the session's scratch folder, finished before opening Codex's. Each gives the recommendation, the best alternative, what it would remove or simplify, what would prove it wrong, and the cheapest test of that.
2. **Test before agreeing.** Run the cheap test of the assumption most likely to sink the choice, **even when both agree**: two models can share a mistake. Settle differences the same way, with the code, the docs or a small prototype. A third approach that joins independently proven strengths is fine. A compromise that weakens both is not.
3. **Both sign.** Save the result as `$R/agreed-plan.md`, with one line per difference saying what settled it. A new `read` run named `plan-check` answers with numbered findings, blocking ones first, argues how this could fail, and ends with `VERDICT: GO` or `VERDICT: STOP`. Claude must be at GO too. A real change to the plan afterwards needs a new verdict.
4. **At most two plan checks per task** (`plan-check`, `plan-check-2`), the ones after a change included. If the second still says `STOP`, or the plan needs a third, no further check starts: take both views and the open points to the user with a recommendation. Neither model overrules the other, and the `GO` from both is still needed before building, unless the user decides the open points. A plan the user changed gets a new count of two, under the next free numbers (`plan-check-3`, `plan-check-4`).

Two GOs are never the user's approval. Changing the goal, spending, deploying and destructive steps stay theirs.
