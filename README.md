# Skills

Reusable skills for Claude Code and Codex, by [fshadrin](https://github.com/fshadrin). Each one lives in `plugins/<name>/` with its own README.

| Skill | What it does |
| --- | --- |
| [codex-handoff](plugins/codex-handoff/README.md) | Claude briefs. Codex builds. Claude checks the work. |
| [daily-review](plugins/daily-review/README.md) | Saves lessons and decisions automatically. Proposes up to one change a day and applies it only with your approval. |

## Install

On Windows, install Git Bash before setting up daily-review. Without it, the plugin can't show a message.

In Claude Code:

```
/plugin marketplace add fshadrin/skills
/plugin install codex-handoff@fshadrin-skills
/plugin install daily-review@fshadrin-skills
```

Or ask your AI: "Read the README of the skill at https://github.com/fshadrin/skills/tree/main/plugins/<name> and set it up for me."

Already installed codex-handoff from `fshadrin/codex-handoff`? It keeps working and updating. To switch to this catalog, see [plugins/codex-handoff/MOVED.md](plugins/codex-handoff/MOVED.md).

MIT licensed.
