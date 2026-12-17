# codex-handoff moved to fshadrin/skills

The old repo, fshadrin/codex-handoff, still points here, so existing installs keep working. To switch to the new catalog in Claude Code:

```
/plugin uninstall codex-handoff@codex-handoff
/plugin marketplace remove codex-handoff
/plugin marketplace add fshadrin/skills
/plugin install codex-handoff@fshadrin-skills
```

Then quit Claude completely and open it again. Your runs and logs in `codex-handoff` in your home folder are not touched.
