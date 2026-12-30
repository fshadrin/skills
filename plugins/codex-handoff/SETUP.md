# Setup, for Claude

You are Claude, and a user has asked you to set up codex-handoff on their computer. Follow these steps in order.

**How to talk to them.** Use the language they wrote in. They may never have used a terminal, so do the work yourself and say in one plain sentence what each step does and why. Ask before you install anything. Never ask for a password, a code or a key: they sign in themselves, in their browser.

**Where this works.** Only in a local Claude Code session on the user's own computer (Windows, macOS or Linux). In a cloud session or on the web, say so and stop.

1. **Git.** Run `git --version`. If it doesn't work, offer to install it: Git for Windows (`winget install --id Git.Git -e`), which also brings the Git Bash this skill needs, or Apple's command line tools (`xcode-select --install`). On a Mac, tell the user to click Install in the window that opens, and wait until it has finished. On Windows, also find Git Bash and check that it starts. It is `bin\bash.exe` in the folder where Git is installed, usually `C:\Program Files\Git`. Don't use the `bash` from Windows itself (WSL). If Git was only just installed, use its full path in this session.

2. **Codex.** Look for `codex`, also in `~/.local/bin`, `/opt/homebrew/bin` and `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin`. If it isn't there, offer to run OpenAI's official installer:
   - Windows (PowerShell): `irm https://chatgpt.com/codex/install.ps1 | iex`
   - macOS and Linux: `curl -fsSL https://chatgpt.com/codex/install.sh | sh`

   This session may not find the new program by name yet. Use its full path, and check that `--version` works.

3. **The skill.** Before you install it, tell the user two things, and go on only if they're fine with both:
   - Claude can use it by itself in any of their projects. Codex then gets the task and can read that project's files, which go to OpenAI.
   - Runs use their ChatGPT plan, which has to be Plus or higher for the model this skill uses (GPT-6.3). If they have bought extra credits, Codex can spend those once the allowance runs out, and with automatic top-up on, ChatGPT can buy more.

   Then install it, or update it if it is already there (ask before replacing a copied folder):
   - If the `claude` command works: `claude plugin marketplace add fshadrin/skills`, then `claude plugin install codex-handoff@fshadrin-skills`. To update: `claude plugin marketplace update fshadrin-skills`, then `claude plugin update codex-handoff@fshadrin-skills`.
   - Otherwise: `git clone -c core.autocrlf=false https://github.com/fshadrin/skills` into a temporary folder, and copy its `plugins/codex-handoff/skills/codex-handoff` folder to `~/.claude/skills/codex-handoff`. Tell the user they can still hand work to Codex with this copy. It lacks the control panel, live activity display, the plugin's four commands, automatic stop reminders and session-start line.

4. **Check.** If the check says perl or its JSON::PP module is missing, the script can't read Codex's files. Git for Windows and macOS bring both. On Linux, offer to install the distribution's perl package (on Debian and Ubuntu, `perl`), then check again. Run `bash <skill folder>/cx.sh check`, on Windows with the Git Bash from step 1. Use this instead of `codex login status`, which can print part of an API key. It ends with `ready` when Git, Codex and the sign-in work, or says what is wrong. Fix that with the user and run it again. The first real run shows whether their plan includes the model.

5. **Sign-in,** only if the check says there is a sign-in problem:
   - Not signed in: ask the user before you go on. Tell them a browser page will open where they sign in to ChatGPT themselves, and that this replaces any earlier Codex sign-in on this computer. Then run `codex login`.
   - Signed in another way, such as with an API key: those runs are billed per use. Tell the user, and let them choose whether to sign in with ChatGPT instead. Don't log them out on your own.
   - Could not tell: find the cause first. Don't start a new sign-in.

6. **Finish.** Tell the user it's ready, and that they need to quit Claude completely and open it again once. Then give them one thing to try in a project folder, in their language: "Use codex-handoff to ask Codex what it would improve first in this project, and show me its full answer."
