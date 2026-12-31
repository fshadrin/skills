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
- Every version has a section in the plugin's `CHANGELOG.md`, newest first (`## 1.2.3 (date)`). A change to what a plugin ships (skills, commands, hooks, plugin.json) adds a line there.
- Run `claude plugin validate .`, the plugin's tests and `bash .github/scripts/docs-check.sh origin/main` before a PR. CI runs the same docs check on every PR.
- Before release, run `bash .github/scripts/real-try.sh <plugin> [<new>] [<old>] [--in <folder>]` to compare the checkout with the latest release on private copies of local records. Keep the results private.
- Script tests run in CI on macOS, Linux and Windows. The Mac is a workflow of its own ("Mac test"). Read its job "Mac result", not the colour of the run: red there is a real failure, and "NOT TESTED" means GitHub had no Mac free, which holds nothing up. A test that makes its own Git repository sets `core.autocrlf false` in it: on Windows a checkout otherwise returns the file with other line endings.
- Don't tag or release by hand. When a version change reaches `main` and the Linux and Windows tests pass there, `.github/workflows/release.yml` creates the tag `<plugin>-v<version>` and a release with that version's change notes.

## Codex limit rule
If Codex hits its usage limit: stop the current step, save progress (commit WIP or write PROGRESS.md), don't open new chats or redo finished work, and report. Fedor decides: reset if available, wait for the weekly reset, or let Claude continue. Never assume a reset.
