# When this session runs a smaller Claude model

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

The split also follows the Claude model this session runs on, without being asked. Place the session by its model's class (its own system prompt names the model; if nothing does, ask, or in an unattended run treat it as mid-size), whatever the plan offers. Always name this session's model in the one-line summary, with what follows from it ("this session runs Sonnet, so Codex plans and a fresh Claude on Opus reviews"; "this session runs Fable, fresh Claude reviews on Opus").

"Opus or stronger" below means Opus and every model Anthropic places above it: Fable and Mythos, the tier above Opus, when this was written. A model this file doesn't name counts as Opus or stronger only where this session's own system prompt or the user places it there. Never guess a model's class from its name.

| This session runs | Claude does itself | What moves elsewhere |
|---|---|---|
| Opus, or a stronger model (Fable, Mythos) | Everything the modes give it | Nothing. Fresh Claude still starts on `claude_model`; if this session's model is stronger, say so in the summary |
| A mid-size model (Sonnet) | Coordinates, builds to an agreed plan, runs the checks, tries the result | Plans, hard diagnosis and Claude's side of any Big, risky or creative decision. Its own read of a diff is not a review: every Standard task gets a fresh review, in Best value too |
| A small model (Haiku) | Coordinates only: writes down the request, runs the script and the checks, reports | All planning, judging and building beyond Small. Before Big, risky or creative work, tell the user and recommend switching this session to the strongest model |

- **Where the moved work goes:** to Codex, unless Codex is the tighter plan, the ladder (step 1) holds it back, the lead mode gives that role to Claude (in Planner and Supervisor the build stays with Claude), or the step needs Claude's independent view. In those cases a subagent on `claude_model` does it. This session doesn't rewrite the content of that work. It still runs the checks, and sends what they find back to whoever did the work.
- **On a mid-size or small model,** Claude's own view in "Decide together", Claude's options and judgement in "Options first" and step 6's diff read come from a subagent on `claude_model`. Every "fresh Claude" starts on `claude_model` whatever this session runs on.
- **This session's own opinion never counts as one of the two views** on a Big decision while it runs a mid-size or small model, and it never overrules a review. Claude's view then comes from a fresh subagent on `claude_model`, and that view counts, also when the user chose a mid-size `claude_model`: name the model in the report ("Claude's view came from Sonnet"). A small `claude_model` gives no view that counts: stop and ask the user.
- **"Claude plans" and "Claude builds"** in Supervisor and Claude-first mean a subagent on `claude_model` for the parts this table moves. If the project bars subagents, or `claude_model` can't be started, stop and ask.
- **If `claude_model` is itself a mid-size model,** the table still applies: moved work goes to Codex where it may, Claude's side comes from a fresh subagent on `claude_model`, and the user is told once that no stronger Claude model is in use.
- **If the session's model changes during the work** (the user switches it, or a limit moves it), apply this table again from that point and tell the user. Finished work and verdicts already given stand. Unfinished work stays where it is only if the new model may do it.
