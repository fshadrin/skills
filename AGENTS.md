# AGENTS.md

Catalog of reusable skills for Claude Code and Codex.

## Layout
- `.claude-plugin/marketplace.json`: the Claude Code catalog (name `fshadrin-skills`). One entry per plugin.
- `plugins/<name>/`: one plugin per skill: `.claude-plugin/plugin.json`, `skills/<name>/SKILL.md` (+ scripts, references), README, tests.

## Conventions
- Skill `name`: kebab-case, at most 64 characters, same as its folder. Never rename a published plugin; if you must, add a `renames` entry in marketplace.json.
- `description`: at most 1024 characters, says when to use the skill.
- Skills are general: no personal names, hostnames, absolute paths, logs or private project details.
- Bump `version` in plugin.json for every release, or installed users won't get the change.
- Run `claude plugin validate .` and the plugin's tests before a PR.

## Codex limit rule
If Codex hits its usage limit: stop the current step, save progress (commit WIP or write PROGRESS.md), don't open new chats or redo finished work, and report. Fedor decides: reset if available, wait for the weekly reset, or let Claude continue. Never assume a reset.
