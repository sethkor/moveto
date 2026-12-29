# Security policy

## Supported versions

Only the latest version on `main` gets fixes.

## Reporting a vulnerability

Please don't open a public issue for a security problem. Report it privately through
[Security → Report a vulnerability](https://github.com/sethkor/moveto/security/advisories/new) instead. You should hear
back within a week. Once it's fixed, the advisory is published with credit to you, unless you'd rather not be named.

These count, for example: parking something `.gitignore` covers, publishing work without asking, printing a secret it
found, or a way for one session's message to put its own words into a remote session's brief.

What moveto protects against, and what it doesn't, is in the [threat model](docs/threat-model.md).

Never put real credentials in a report. If a secret was pushed, revoke it first: deleting the branch isn't enough.
