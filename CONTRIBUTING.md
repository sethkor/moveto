# Contributing

Bug reports, fixes and ideas are welcome. This is a small, single-maintainer project, so please open an issue to talk
about anything bigger than a small fix before you spend time on it.

## Making a change

1. Fork the repository and branch from `main`.
2. Scripts are plain bash that also runs on macOS's own bash 3.2, plus `git`, `perl` and `curl`.
3. Run the checks CI runs:

   ```sh
   shellcheck plugin/scripts/*.sh tests/*.sh tools/*.sh
   tests/test.sh
   tools/check-version.sh
   claude plugin validate --strict --profile directory ./plugin
   ```

   The tests use throwaway repositories and need no network or credentials. Add one for any behaviour you change.
4. Changed the skill? Say in the pull request how you tried it. Its handoff template and the takeover test in
   `tests/test.sh` must keep doing the same steps.
5. Open a pull request saying what changed and why.

Never put real tokens, private repository names or someone's handoff text in an issue, a test or a pull request.

## Releases

Only the maintainer releases:

1. A version pull request: `tools/set-version.sh X.Y.Z` and nothing else. CI checks that the version went up and is the
   same everywhere. Between its merge and step 2, new installs fail, as they ask for a tag that isn't there yet.
2. A tag `vX.Y.Z` on `main`'s head, signed with a key in `.github/allowed_signers`.
3. Actions → Release → Run workflow on `main` with that version. It checks the tag and its signature, runs CI again, and
   publishes the files with their checksum and build provenance. A pushed tag alone releases nothing.

The release key in `.github/allowed_signers` is Ed25519 (fingerprint
`SHA256:OoKfTqc/5zR//CwLUoqkW7/19oiu/SalEHuNLr5lckc`). Once v0.1.1 is released, a pull request replaces it with the RSA-4096
key that v0.1.1 publishes in [docs/verify-release.md](docs/verify-release.md#the-release-key-changes-after-v011), which signs
every later release (fingerprint `SHA256:c6fr2KnLd/+lYMFAci/5bNSbsH+n5wowTo22HGUNa0w`).

Make any planned change of key that way: publish the new one in a release the old one still signs, then take the old one
out. A leaked key can't vouch for the next: take it out at once, and announce the new one somewhere else too.

A ruleset on the GitHub repository blocks moving and deleting tags, for everyone, and another lets only administrators make
one. A release's files can't be changed either (GitHub's immutable releases). A bad release is fixed by a new version.

A pull request that changes only the Markdown at the top of the repository skips the slow checks.

By contributing you agree that your work is licensed under the [MIT license](LICENSE).
