# Privacy

**The moveto project collects nothing.** It has no telemetry, analytics or accounts, and no server of its own. The
maintainer never receives your code, your handoffs or how you use it.

## Where your work goes

moveto is instructions and scripts that Claude Code runs on your computer. When you ask it to move work:

| To | What | When |
|---|---|---|
| Your repository's Git remote, such as GitHub | A copy of your commits and unfinished changes, and a handoff note about the task | Each session it parks |
| Claude's scheduled tasks, in your claude.ai account | A short brief: the repository, the branch and the commit to take over | Each remote session it starts |
| The remote session: in Claude's cloud, or on a computer of yours | What that session reads from the repository | Once it takes over |
| GitHub's public API, without your login | The repository's name, to see whether it's public | Only for a GitHub repository, when `gh` can't say |

- **Anyone who can read the repository can read the parked work.** In a public repository that's everyone, so moveto asks you
  first. It also refuses files that look like secrets, but it won't catch every one: see [Safety](README.md#safety).
- **Claude Code sends what a session reads to Anthropic,** or to whichever provider you've set it up with, as it does without
  moveto. Their privacy terms and your settings apply to that, not this page.

## What is kept, and removing it

- **Parked work** stays on `handoff/` branches of your Git remote until you delete them.
- **The brief and the remote session** stay in your claude.ai account: see
  [claude.ai/code/routines](https://claude.ai/code/routines) and your session list.
- **On your computer:** the `moveto.*` settings in your Git configuration, if you set any. `git config --global --unset
  moveto.environment` removes the default remote. Claude Code keeps its own session history.

## GitHub

Installing or updating moveto fetches it from GitHub. That, and opening an issue, falls under
[GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
Leave private code, names and tokens out of what you post.

## Questions and changes

Open an [issue](https://github.com/sethkor/moveto/issues), or report a privacy problem that shouldn't be public
[privately](SECURITY.md). Changes to this page are in its [history](https://github.com/sethkor/moveto/commits/main/PRIVACY.md).
