# If Codex isn't available here

Part of the codex-handoff skill. `SKILL.md` in the folder above says when to read this. Names such as "step 6" and `$R` are the ones defined there.

It ends with `ready` when Git and Codex start and Codex is signed in with ChatGPT. It doesn't test the model: the first real run does. Otherwise it says what is wrong:

- **Sign-in or settings problem:** follow step 5 and stop. The fallback below doesn't apply.
- **Git or Codex is missing or doesn't start:** tell the user in plain words, point them to the setup guide at https://github.com/fshadrin/skills/tree/main/plugins/codex-handoff and offer to help fix it. Use the fallback only if they'd rather go on without Codex.
- **Cloud session:** use the fallback.

1. **Say so first,** in one line: Codex can't take part here, and the work can move to a Claude Code session on the user's own computer.
2. **Never pass Claude's work off as Codex's.** Don't write a plan, review or verdict under its name, and don't report one that didn't happen.
3. **Ordinary work that is not in Max quality:** Claude may build it where the project's rules and the selected lead mode allow. Keep all required independent tests and reviews, using fresh Claude where permitted. If a required step specifically needs Codex, stop before that step. The report says Codex didn't see the work.
4. **Big, risky or creative work, any task the user put in Max quality, and anything the project reserves for Codex:** prepare what doesn't need Codex (facts, the brief, Claude's own proposal or options), save it where a session on their computer can get it, and stop there. The user may explicitly override Max quality for that exact task; permission to work without Codex alone is not that override. With that override, "While Codex is stopped" in step 5 says what Claude may do. Project rules, required decisions, independent reviews and safety gates still apply. If any can't be met, stop.

Never install Codex without the user's OK, sign in for them, or copy a Codex login from another machine. A limit or a failed run on a working setup is different: follow step 5.
