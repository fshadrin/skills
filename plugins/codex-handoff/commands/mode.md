---
description: Show or switch the budget mode and the lead mode (Codex-first, Claude-first, Best value, Two lanes, Max quality; Auto, Supervisor, Planner, Lead)
argument-hint: "[mode] [for this conversation | always | everywhere]"
---

The user wants to see or change the codex-handoff modes: $ARGUMENTS

With no mode named, run `bash "${CLAUDE_PLUGIN_ROOT}/skills/codex-handoff/cx.sh" plans` and say which budget and lead mode apply in this project and where each comes from: this conversation, the project's default, or `plans.md`.

With a mode named, apply it as the codex-handoff skill says under "Budget modes" and "Lead modes": for this conversation by default, as the project's default in that project's memory if they say "always", and in `plans.md` if they say "everywhere". Say in one line who now plans, builds, tests and reviews. Big decisions, risky changes and creative work stay in Max quality whatever is chosen.
