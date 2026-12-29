# Privacy

**The moveto project collects nothing.** It has no telemetry, analytics or accounts, and no server of its own. The
maintainer never receives your code or your handoffs. GitHub shows them how often the repository is cloned or downloaded, as
totals only.

## Where your work goes

moveto is instructions and scripts that Claude Code runs on your computer. When you ask it to move work:

| To | What | When |
|---|---|---|
| Your repository's Git remote, such as GitHub | A copy of your commits and unfinished changes, and a handoff note about the task | Each session it parks |
| Claude's scheduled tasks, in your claude.ai account | A short brief: the repository, the branch and the commit to take over | Each remote session it starts |
| The remote session: in Claude's cloud, or on a computer of yours | What that session reads from the repository | Once it takes over |
| GitHub's API | The repository's name, to see whether it's public: through `gh` with your login, or without a login if `gh` can't say | Each GitHub repository it parks from |
| The Git remotes of the clones it looks through | An ordinary `git fetch` | When it lists what exists only on your computer |
| The remote session, through your claude.ai account | A message asking it to stop and hand back | When you bring work back |

- **Anyone who can read the repository can read the parked work.** In a public repository that's everyone, so moveto asks you
  first. It also refuses files that look like secrets, but it won't catch every one: see [Safety](README.md#safety).
- **Claude Code sends what a session reads to Anthropic,** or to whichever provider you've set it up with, as it does without
  moveto. Their privacy terms and your settings apply to that, not this page.

## What is kept, and removing it

- **Parked work** stays on `handoff/` branches of your Git remote until you delete them. A Git host may keep a deleted branch's
  commits for a while, and anyone who fetched them still has them.
- **The brief and the remote session** stay in your claude.ai account: see
  [claude.ai/code/routines](https://claude.ai/code/routines) and your session list.
- **On your computer:** the handoff note, in a temporary file; copies of the parked files inside the clone's `.git` folder; and the `moveto.*` settings in your Git configuration, if you set any. `git config --global --unset
  moveto.environment` removes the default remote, and `--local` in place of `--global` one set for a single repository. Claude
  Code keeps its own session history.
- **In your clones:** fetching also brings in a copy of each `handoff/` branch. After deleting them on the remote, run
  `git fetch --prune` in each clone. Git removes the files themselves some time later.
- **On a remote computer of your own:** the clone, and the folder the session worked in, until you remove them.

## GitHub

Installing or updating moveto fetches it from GitHub. That, and opening an issue, falls under
[GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
Leave private code, names and tokens out of what you post.

## Questions and changes

Open an [issue](https://github.com/sethkor/moveto/issues), or report a privacy problem that shouldn't be public
[privately](SECURITY.md). Changes to this page are in its [history](https://github.com/sethkor/moveto/commits/main/PRIVACY.md).
