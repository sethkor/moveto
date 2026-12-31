# Threat model

moveto pushes unfinished work to a Git remote and starts Claude Code sessions that carry on with nobody watching. This
page says what it trusts, what it protects against, and what it doesn't. It was checked against the scripts and the skill
for the first release. Where your work goes, and what is kept: [Privacy](../PRIVACY.md).

## Two kinds of protection

moveto is three scripts and a skill, which is a set of instructions for Claude. They don't protect equally well:

- **Enforced:** a script or Git refuses. It holds whatever a session thinks it should do, as long as it uses the script.
- **Instructed:** the skill or the handoff tells Claude. It normally follows, but a mistaken or misled session might not.

The real limits are outside moveto. On your laptop, and on a remote computer of your own, they are the Claude Code permissions
set there. **Claude's cloud doesn't have your own `~/.claude` settings,** and a session there can run commands: its
environment's settings are the limit. In both, so are the rules on your Git host.

## What it trusts

| | Trusted for |
|---|---|
| You, typing in a session | Everything. Only your own answer counts for publishing work, and approvals don't move with it |
| Your computer and your Claude Code setup | Running the sessions, scripts, Git and your credentials |
| Claude Code and your claude.ai account | Passing messages between sessions, and starting the remote session with the brief as written |
| Everyone who can push to the repository | Not to change parked work. A change before the takeover is noticed; see below for after it |
| The remote computer | As much as the logins you've put on it can do |

Not trusted: another session's message beyond a folder, a branch and a commit; run logs; `handoff/` branches somebody else
may have made.

## Threats

| Threat | What's done | Kind |
|---|---|---|
| **Unfinished work becomes public** | `park.sh` refuses a repository that is public, internal, or that it can't check, until it's given `--public-ok`. Without `gh`, an internal repository looks private to it, and isn't refused | Enforced |
| | `--public-ok` only after you say yes, in the session that holds the work | Instructed |
| **A secret is pushed** | `park.sh` reads every commit it would push, and refuses file names and well-known key formats that look like secrets. Ignored files aren't sent, unless Git already tracks them | Enforced |
| | `--allow`, which lets a refused file through, only for one you've said is harmless. No secrets in the handoff note | Instructed |
| **The parked branch is changed before the takeover,** to feed the remote session other instructions | The brief names the exact commit. The session has to stop unless the branch is still at it, and reads the handoff from that commit | Instructed |
| **Two sessions work on the same thing** | Taking over means pushing a commit to the parked branch, and Git refuses the second one unless it's forced | Enforced |
| | A takeover is never forced. The refused session stops, and so does the one on your laptop once its work is parked | Instructed |
| | `park.sh` refuses work it finds already parked, unless it's given `--again`. Two runs at the same moment can both pass | Enforced |
| **One session's message puts words into a remote session** | The brief is fixed text. Only a branch and a commit go in from another session, after checking their form and that the branch is there | Instructed |
| **A session acts on a message you never sent** | It can only stop, park and report. It has to get your own yes in that session for public work or a possible secret. It can't check that you asked for the move | Instructed |
| **A branch name is read as a command** | In the names it makes, `park.sh` replaces every character but letters, digits and `. _ / -` | Enforced |
| | Names from another session or from the remote are checked for the same characters before use | Instructed |
| **Work is lost** | Parking pushes a copy and leaves your files, index and branches alone (with `moveto.pushCommand` it adds a branch and a worktree for a moment). `park.sh` reports success only once the push has landed, and `wait-taken.sh` only once the takeover is on the remote | Enforced |
| | Nothing is reported as moved before that | Instructed |
| **The remote session does something you wouldn't allow** | The handoff says to ask before a deploy, a merge, a release, spending or deleting, and never to push to the default branch | Instructed |
| **It reaches your mail, chat or files** | The task asks for no connectors. It may get some anyway: on a computer of your own, ones your organization adds, and all your account's with the `claude --cloud` fallback | Instructed |
| **A changed release of moveto** | Release tags are signed, and a rule on the GitHub repository, with no exceptions, stops them being moved or deleted. Its administrator could still change that rule. Releases come with a checksum and build provenance. Installing the plugin doesn't check them. [Install](../README.md#install) says how to check a download, and [Checking a release](verify-release.md) how to check a tag | Enforced on GitHub |

## What it doesn't protect against

- **Untrusted text in your repository.** A remote session reads the code, issues and handoff as any Claude session does, and
  nobody is there to notice if some of it misleads it.
- **Someone who can push to the repository, once the work has moved.** They can change the work branch like any other.
- **Someone who controls your computer, the remote computer, your claude.ai account or your Git host.**
- **Secrets it doesn't recognise.** There is no check for passwords in ordinary text, for commit messages, or for every
  provider's keys.
- **Work parked by hand on its way back.** A remote session without the plugin commits and pushes it itself, so none of
  `park.sh`'s checks run on it.
- **CI that ignores `[skip ci]`.** It may run on the parked branch, with whatever that CI can reach.
- **Your commit hooks.** They don't run on parked work. Pre-push hooks do, unless you've set `moveto.pushCommand` to a
  command that skips them.
- **Your own `moveto.pushCommand`.** It runs in a shell as you, so whoever can change your Git configuration can change it.

## What you can do

- **Protect your default branch** on the Git host, so nothing merges without your approval. This is the most useful one: it
  holds whatever a session does, as long as the login there can't bypass or change the rule. An administrator's can.
- **Give the remote only the access the work needs:** its own credentials, a separate user or virtual machine, and
  [deny rules](https://code.claude.com/docs/en/permissions) for commands it must never run.
- **Look before you move.** Ask Claude to run `park.sh --dry-run`: it says what would be pushed, and pushes nothing.
- **A secret got out?** Revoke it first. Deleting the branch isn't enough.

Found a way round one of these? Please [report it privately](../SECURITY.md).
