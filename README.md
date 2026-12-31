# moveto

[![CI](https://github.com/sethkor/moveto/actions/workflows/ci.yml/badge.svg)](https://github.com/sethkor/moveto/actions/workflows/ci.yml)
[![CodeQL](https://github.com/sethkor/moveto/actions/workflows/codeql.yml/badge.svg)](https://github.com/sethkor/moveto/actions/workflows/codeql.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/sethkor/moveto/badge)](https://scorecard.dev/viewer/?uri=github.com/sethkor/moveto)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/18970/badge)](https://www.bestpractices.dev/projects/18970)
[![Release](https://img.shields.io/github/v/release/sethkor/moveto)](https://github.com/sethkor/moveto/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

Move the work of your laptop's Claude Code sessions to remote sessions before you close the lid.

You have a few Claude Code sessions running and have to leave. `/moveto` in one of them asks the others to stop, parks
each one's unfinished work on a branch with a handoff note, starts a remote session for each, and says "You can go" once
those sessions have really taken over.

It moves the **work**, not the conversation: the remote session starts fresh from the handoff.

**Only one session, in the desktop app?** Its own
[Continue in cloud](https://code.claude.com/docs/en/desktop) carries a summary of the conversation over, and may be all you need.

## How it works

```mermaid
sequenceDiagram
    participant L as Laptop session
    participant G as Git remote
    participant R as Remote session
    L->>G: park.sh pushes handoff/my-branch: your commits, unfinished changes, handoff.md
    L->>R: a one-off scheduled task, with a short fixed brief
    R->>G: checks the branch is still at the parked commit, then pushes a "Taken over" commit
    L->>G: wait-taken.sh sees that commit
    Note over L: "You can go"
    R->>G: carries on, on your real branch
```

- **Your files, index and branches aren't touched.** Parking pushes a copy. (With a push command of your own, below, it
  makes a `handoff/` branch and a temporary worktree here, and removes them again.)
- **Parked work stays off your real branch,** on one with no pull request. Its last commit says `[skip ci]`, which most
  CI services honour. Check yours if a new branch sets something off.
- **Only one remote session gets the work.** The "Taken over" commit is the claim, and git refuses a second one.
- **It gets exactly what was parked.** Its brief names the commit, and tells it to stop if the branch has changed since.

## Requirements

- Claude Code with a claude.ai login on a plan that has [cloud sessions](https://code.claude.com/docs/en/claude-code-on-the-web)
- macOS or Linux, with `git` 2.35 or later, `perl` and `curl`; `gh` is used if it's there
- For Claude's cloud: the repository on GitHub, with [Claude given access to it](#claudes-cloud-the-default)

The work goes to Claude's cloud unless you choose [a computer of your own](#where-the-work-goes).

Tested with Claude Opus 5.6, Sonnet 5.6 and Haiku 5.5: each read moveto's instructions and said what it would do in a set of
cases about where work goes and setting the default. All three got them right. That isn't a full move with each model. The remote
session uses the same model as the session that starts it, except with the `claude --cloud` fallback, which uses your default
model.

## Install

In Claude Code:

```text
/plugin marketplace add sethkor/moveto
/plugin install moveto@moveto
```

That installs the latest release. `claude plugin update moveto@moveto` gets the next one.

Release tags are signed, and each release has its build provenance. To check a download, such as v0.1.0:

```sh
sha256sum -c SHA256SUMS   # on macOS: shasum -a 256 -c SHA256SUMS
gh attestation verify moveto-v0.1.0.tar.gz --repo sethkor/moveto \
  --signer-workflow sethkor/moveto/.github/workflows/release.yml --source-ref refs/heads/main
```

The key that signs the tags changes after v0.1.1: [how to check a tag, and both keys](docs/verify-release.md).

## Use

| Type | To |
|---|---|
| `/moveto` | move every session on this computer to your [default remote](#set-your-default) |
| `/moveto cloud` | move every session to Claude's cloud, this time |
| `/moveto <name>` | move every session to that [environment](#where-the-work-goes), such as your own server, this time |
| `/moveto this` | move only this session, to your default remote |
| `/moveto this cloud` | move only this session to Claude's cloud, this time |
| `/moveto this <name>` | move only this session to that environment, this time |
| `/moveto this back` | [bring back](#bringing-work-back) the work this session moved |
| `/moveto back` | bring back work moved from this repository, or by this session's `/moveto`: it asks which, if there's more than one |
| `/moveto default <name>` | [set your default remote](#set-your-default): `cloud`, a cloud environment's name, or your own server or virtual machine |

`/moveto to <name>` works as well. If what you type is only part of a computer's name, such as `/moveto home` for
`home-server`, or fits none or several, it asks first.

Or say "I have to take the laptop". Each session answers with moving, stays or done. Work that needs the laptop itself,
such as a browser login or a local database, stays, paused.

**First time?** Try `/moveto this` on something small. To see what a move would push, without pushing it, ask Claude to run
`park.sh --dry-run`.

### Set your default

Your default remote is where plain `/moveto` sends work. It's Claude's cloud until you choose something else, and it can be
Claude's cloud or a server or virtual machine of your own that's [set up for it](#a-computer-of-your-own). In Claude Code, on
your laptop:

| Type | To |
|---|---|
| `/moveto default my-server` | make your own computer the default, by its hostname |
| `/moveto default cloud` | make Claude's cloud the default |
| `/moveto default` | see what it is now, and what you can choose |

It applies to every repository. For just one, add "for this repository": that one wins there. With several servers on one
computer, add the folder: `my-server:app`. If the end of the hostname changes, put a `*` there: `my-server-*`.
With several cloud environments, use the name of the one you want in place of `cloud`.

It's kept in your git settings, so `git config --global moveto.environment 'my-server'` does the same from a terminal or a
setup script. Keep the quotes: a cloud environment's name can have spaces, as in `'My env'`.

Names can have letters, digits, spaces and `. _ : / -`. With anything else in a name, `/moveto default` refuses it: rename the
environment or folder, or say where to each time you move.

## Bringing work back

Moved work stays with its remote session until you ask for it. Back at the laptop, it comes back to the session you ask:

- **`/moveto this back`**, in the session that was working on it, still open or reopened with `claude --resume`. It remembers
  its conversation up to the move, so this is usually best.
- **`/moveto back`**, in any session there that has moveto and is in the same repository. Name the work if you like:
  "bring back the work from my-branch".

If you typed `/moveto` in another session, paste that one's last message about the move too, if you have it: its link and IDs
save Claude a search.

The session you ask tells the remote one to stop and push or park what it has, checks that it did, and only then takes the
work over, so that two sessions don't work on it at once. If the remote session hasn't started yet, yours
switches off its scheduled task and takes over what was parked. If it doesn't answer, you get its link, to stop it yourself.
One real return, from a computer of our own, has worked. We haven't yet tried one from Claude's cloud, or with the `back` commands.

- **It comes back in a new worktree, on a new local branch name.** If the remote session opened a pull request, the work
  carries on in that one. Your old branch and files are still as they were when you moved,
  so they're out of date: don't carry on in them. Claude compares them with what came back, and removes them only if you agree.
- **Only the work comes back,** with a handoff note if it was unfinished, not the remote session's conversation.
- **You don't have to bring it back.** The remote session can finish it, and you can talk to it at
  [claude.ai/code](https://claude.ai/code).

## Where the work goes

A remote session runs in one of the *environments* on your Claude account. The ones you have are in the environment
selector at [claude.ai/code](https://claude.ai/code), or ask Claude "which environments can I move to?".

### Claude's cloud (the default)

Each session gets a fresh virtual machine with a clone of your repository. Your laptop can be off.

1. Open [claude.ai/code](https://claude.ai/code) once and follow its setup: it makes your first environment.
2. Give Claude access to the repository on GitHub, private ones included: install the Claude GitHub App when it asks, or
   run `/web-setup` in Claude Code to use your `gh` login.
3. If your project needs tools, packages or variables to build or test, add a setup script or variables to the
   [environment](https://code.claude.com/docs/en/cloud-environments). It limits network access unless you change that.

The cloud has only what's in the repository. Your own `~/.claude` settings and instructions, ignored files such as
`.env`, and anything on your home or office network aren't there.

### A computer of your own

A desktop or server that stays on, for work that needs your tools or your network. It runs `claude remote-control`, and then
it's one of your environments: [Setting up your own remote](#setting-up-your-own-remote) has the steps.

Claude Code lists it to moveto by its hostname and folder, such as `my-server:app:1a2b`, whatever `--name` you give it. Use it
once with `/moveto my-server`, or [make it your default](#set-your-default) with `/moveto default my-server`.

The hostname is enough if you run one server there; with one for each repository, add the folder, such as `my-server:app`, and
set each default "for this repository". Leave the end off: it can change. If what you gave fits no environment, or more than
one, moveto asks you and doesn't pick another by itself. It also asks if you have several cloud environments and none is called
"Default".

## Safety

It pushes unfinished work and starts sessions nobody is watching, so know this first:

- **A remote session can run commands and push to the repository without asking you.** The handoff tells it to ask before
  a deploy, a merge, a release, spending or deleting. That is an instruction, not a lock. Protect your main branch.
- **Approvals don't move.** What you agreed to on the laptop is asked again.
- **Public repositories:** parked work is public at once, so it asks you first. It also asks if the repository is internal
  (everyone in the company can read it), or if it can't tell. Without `gh`, an internal repository looks private to it.
- **Secrets:** it refuses files that look like secrets, by name and by some well-known key formats. It won't catch every
  secret. Ignored files aren't sent, unless git already tracks them.
- **It says what it leaves out:** repositories inside your repository, submodules with changes, and files you told git not
  to look at.
- **Your commit hooks don't run on parked work.** Pre-push hooks do. If your pushes have to go through a command of your
  own, set `git config --global moveto.pushCommand '<command>'` ([park.sh](plugin/scripts/park.sh) says how it's run):
  then the hooks run only if that command runs them. Set it on each computer that needs it.
- **Connectors** (mail, chat, drive): moveto asks for none unless you want them. A remote session can have some all the
  same: ones your organization adds, and your account's with the `claude --cloud` fallback. **On a computer of your own they
  may be there anyway:** in a real test, a session there was offered the account's mail, chat and drive tools although its
  task listed none. Why isn't confirmed.
- **What other people's text says:** a remote session reads your repository and the handoff like any Claude session, so
  the usual care about untrusted content applies.

`handoff/` branches stay on the remote until you delete them, and each move leaves a finished entry at
[claude.ai/code/routines](https://claude.ai/code/routines).

moveto collects nothing about you. Where your work goes, and how to remove it: [Privacy](PRIVACY.md).
What it protects against, and what it doesn't: [Threat model](docs/threat-model.md).

## Setting up your own remote

Only for [a computer of your own](#a-computer-of-your-own); Claude's cloud needs none of this. The aim is a computer where
Claude can do the whole job, from fetching to testing to pushing, with nobody there to answer a question.

**On Proxmox VE?** pvebakery, a separate project of ours that builds and refreshes Proxmox guests, has a
[`claude-remote` example](https://github.com/sethkor/pvebakery/tree/main/examples/claude-remote): a virtual machine that runs
the server, and moves to a new image for each Claude Code release or Debian fix, only when it's idle. It covers installing
Claude Code and Git, and step 3. The rest is still yours:

- Log in once, as its README shows.
- Add your project's tools to its recipe. Tools installed by hand on the system disk are gone after the next rebuild.
- Set up Git's name, email and logins, and your Claude Code setup, as its user `rc`. That user's home, `/data/rc`, is kept
  through rebuilds. Put your clones in `/data/rc/work`, and files such as `.env` under `/data/rc` too.
- Set your default with `/moveto default claude-remote-*`. It has two virtual machines that take turns, so the end of the
  hostname changes. Just after a switch both may be listed, and then moveto asks which.

We run a server built much like it, but nobody has yet moved work to one made from the example as it is, so
[try it](#4-try-it-before-you-need-it) first.

### 1. Install what the work needs

Nothing on your laptop goes along but the work itself. On the remote, set up:

- **Claude Code,** signed in to the same claude.ai account with `claude auth login`. An API key or a `claude setup-token`
  token won't do. On a Team or Enterprise plan, an owner has to turn Remote Control on first.
- **Git,** 2.35 or later, with your name and email set, and `gh` signed in if you use GitHub.
- **Your project's tools,** in the versions your laptop has: languages, package managers, linters, test tools, Docker,
  databases.
- **What git doesn't carry:** `.env` files, credentials, test data. Give it its own credentials with only the access the
  work needs, not copies of yours.
- **Your Claude Code setup,** if the work relies on it: your own `~/.claude/CLAUDE.md`, skills, plugins and MCP servers.
  moveto itself isn't needed there.

### 2. Clone the repository

Check that `git fetch` and `git push` work without asking for anything: no password, passphrase or host key question. If
pushes from that computer have to go through a command of your own, set [`moveto.pushCommand`](#safety) there too.

### 3. Start the server

In the clone, in `tmux` or `screen` so that it outlives your login:

```sh
claude remote-control --spawn worktree
```

Answer its questions the first time. `--spawn worktree` gives each session its own copy of the files.

**Files git ignores, such as `.env`, won't be in moved work.** It gets a new folder made with plain `git worktree add`. If the
build needs such a file, keep it outside the clone, and say in the repository's `CLAUDE.md` how to put it in place, such as with
a setup script.

**Several repositories?** Start one server in each clone. Or, if the clones are all in one folder, start a single one there
without `--spawn worktree`: a session that takes work over makes its own worktree.

### 4. Try it before you need it

At [claude.ai/code](https://claude.ai/code), start a session in the new environment and ask:

> Check that this computer is ready for work on this project. In a new worktree made with `git worktree add`, put the ignored
> files it needs in place, install its dependencies, build it and run the tests. Then push a throwaway branch
> called `moveto-trial`, holding only the latest commit that's already on the remote, through the command
> `git config moveto.pushCommand` prints, if it prints one. Tell me what's missing.

Delete that branch afterwards, on your Git host's site if need be: a push command of your own may not be able to.

Then, on your laptop, try `/moveto this <name>` with something small ([how it's named](#a-computer-of-your-own)), and have it
build and test there too. Starting a session there from another computer has worked in our use, but Claude
Code's documentation for scheduled tasks doesn't mention it.

### Tips

- **A tool works in your terminal but not in a session?** Its folder may be missing from the `PATH` of the shell that started
  the server, which is common with version managers. Fix that, then restart the server.
- **Keep it awake and running.** Turn sleep off. The server also stops after about 10 minutes without a network, and doesn't
  come back by itself after a reboot, so check that it's up before you leave.
- **Limit what it can do.** A session there runs as you, with that computer's files, logins and Claude Code permissions, and
  nobody watching. A separate user account, or a virtual machine, with only this work's access is safest. Add
  [deny rules](https://code.claude.com/docs/en/permissions) for commands it must never run. It may also have your account's
  connectors, such as mail: see [Safety](#safety).
- **Keep it up to date.** After updating Claude Code, restart the server when no session is busy.

[More about Remote Control](https://code.claude.com/docs/en/remote-control)

## The scripts

They work without Claude too. Each one's usage is at its top.

| Script | Does |
|---|---|
| [park.sh](plugin/scripts/park.sh) | pushes a copy of a worktree's unfinished work to a `handoff/` branch |
| [local-only.sh](plugin/scripts/local-only.sh) | lists what exists only on this computer |
| [wait-taken.sh](plugin/scripts/wait-taken.sh) | waits for a remote session's "Taken over" commit |

## AI assistance

AI tools have helped write this repository, its scripts and tests included. Every change is reviewed and tested before it's merged.

## Contributing and sponsoring

Ideas and fixes are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). Found a security problem? See [SECURITY.md](SECURITY.md).
If it's useful to you, you can [sponsor me on GitHub](https://github.com/sponsors/sethkor). Thank you.

moveto is an independent project, not made or endorsed by Anthropic. Claude is Anthropic's trademark.
