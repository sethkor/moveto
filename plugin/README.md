# moveto

Move the work of your laptop's Claude Code sessions to remote sessions before you close the lid.

`/moveto` in one session asks your other sessions to stop, parks each one's unfinished work on a branch with a handoff note,
starts a remote session for each, and says "You can go" once those have really taken over. `/moveto this` moves one session,
`/moveto cloud` or `/moveto <name>` chooses where, `/moveto default <name>` sets where it goes from then on, and `/moveto back`
brings work back.

It moves the work, not the conversation: a remote session starts fresh from the handoff.

## What it runs, sends and starts

- **Runs** three shell scripts on your computer, with `git`, `perl`, `curl` and, if it's there, `gh`. They don't change your
  files, index or branches.
- **Runs a push command of your own,** only if you set `git config moveto.pushCommand`: `park.sh` makes a temporary
  worktree and a local `handoff/` branch for it, and removes them afterwards. They stay if `park.sh` is killed outright; the
  branch also stays if your command added to it, and it says so. Where your work goes is then up to that command.
- **Sends** your unfinished work and the handoff note to your own git remote, on a new `handoff/` branch: commits you
  haven't pushed and every change that isn't ignored. It asks GitHub whether the repository is public. Unless you
  set a push command, nothing goes anywhere else, and it collects no data.
- **Asks you first** if the repository is public or internal, or if it can't tell (without `gh`, an internal one looks private). It refuses files that look like secrets, though it
  can't catch every one.
- **Messages** your other Claude Code sessions on the same computer, asking them to park their work.
- **Starts** remote Claude Code sessions on your account, as one-off scheduled tasks, in Claude's cloud or on your own
  computer running `claude remote-control` if you choose it. Nobody is watching them. They can run commands and push to
  the repository without asking, so protect your main branch. moveto asks for none of your connectors (mail, chat, drive)
  unless you want them, but on your own computer they may be there anyway: in a real test they were, and why isn't confirmed.
- **Never passes on an approval.** What you agreed to on the laptop is asked again.

## Install

In Claude Code 2.1.275 or later:

```text
/plugin install moveto --marketplace sethkor/moveto
```

## Requirements

Claude Code with a claude.ai plan that has cloud sessions, on macOS or Linux. For Claude's cloud, a GitHub repository
Claude has access to.
It does nothing useful in chat or Cowork. Work goes to Claude's cloud unless you choose a computer of your own:
https://github.com/sethkor/moveto#where-the-work-goes

More, with how to install and check a release: https://github.com/sethkor/moveto. Problems and ideas:
https://github.com/sethkor/moveto/issues. MIT licence.
