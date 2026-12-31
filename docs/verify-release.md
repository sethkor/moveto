# Checking a release

This is optional. Installing moveto checks none of it.

To check a downloaded file's checksum and build provenance, use the commands in the [README](../README.md#install). This page
is about the release's tag.

## The tag

Each release's tag is signed with the maintainer's SSH key. Check it against a copy of the key that you keep yourself, not
one you fetched at the same time: a repository someone had taken over would show a key to match. The key changed after
v0.1.1:

| Releases | Key | Fingerprint | Keep it in |
|---|---|---|---|
| After v0.1.1 | RSA, 4096 bits | `SHA256:c6fr2KnLd/+lYMFAci/5bNSbsH+n5wowTo22HGUNa0w` | `signers` |
| Up to v0.1.1 | Ed25519 | `SHA256:OoKfTqc/5zR//CwLUoqkW7/19oiu/SalEHuNLr5lckc` | `signers-old` |

**Keep each key in a file of its own.** The old key signs nothing new, so a later release signed with it isn't genuine. With
both keys in one file, git would accept it.

### Get the key

- **You have a copy of the old key.** An older clone may have it too, in `.github/allowed_signers`.
  1. Keep it in `signers-old`. If you called it `signers`, as v0.1.1's copy of this page said, rename it:
     `mv signers signers-old`.
  2. Check v0.1.1's tag with it, [as below](#check-a-release). If that fails, stop.
  3. Copy the `ssh-rsa` line that `git show v0.1.1:docs/verify-release.md` prints into a new `signers` file, with nothing else
     in it. v0.1.1 is the last release signed with the old key, and it publishes the new one for this.
- **You have neither key.** You have to trust one copy to start with. Put the first line [below](#the-two-keys) in a new
  `signers` file, and compare its fingerprint, which `cut -d' ' -f3,4 signers | ssh-keygen -lf -` prints, with the RSA-4096
  one in [v0.1.1's release notes](https://github.com/sethkor/moveto/releases/tag/v0.1.1). Both come from the same GitHub
  account, so that doesn't catch a stolen account. Keep the file for every later check.

### Check a release

**For v0.1.0 or v0.1.1,** use `signers-old` in place of `signers` in the command below. `git rev-parse refs/tags/vX.Y.Z` must
also print the ID listed here. A tag with another ID isn't the one that was released, even if its signature passes.

| Tag | Object ID |
|---|---|
| `v0.1.0` | `07c507dd54dd86d08d5b826e94f18cbd1f8ec3aa` |
| `v0.1.1` | `0514f59294af439125be479eed745800bf26bb12` |

Those are the only tags the old key signed. The first release after v0.1.1 is the first to have this list in a signed tag.

**For any release,** in a clone, with your key's file there, and the release's version in place of `vX.Y.Z`:

```sh
git fetch --tags
git -c gpg.ssh.allowedSignersFile="$PWD/signers" -c gpg.program=false -c gpg.openpgp.program=false \
  -c gpg.x509.program=false verify-tag -v vX.Y.Z && echo VERIFIED
```

It passed only if all of these are true:

- The last line is `VERIFIED`.
- A line says `Good "git" signature for moveto-release with`, then your key's fingerprint.
- The line starting with `tag` names the version you asked for.

**`Good "git" signature` alone isn't enough:** git also prints that for a key that isn't in your file, followed by
`No principal matched`. That's a failed check.

The three `false` settings make git refuse any other kind of signature, which it would check against your own keyring
instead of that file.

### The two keys

The line for `signers`, for releases after v0.1.1:

```text
moveto-release namespaces="git" ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDBmjTI1dXGeCP5D4QbLgj0JTquQjJMJJghQ9io14+gNkft08kQLzoFhqjUfegz+AkuACmiWeTqVdewsWBIgih0vE8ajNUMqLkcWqECpS70sHkwAG0R8MCaK86JxYWbOgIbQxb8gmYY1Sek20ay+oGSGv0PfGDNVyKyQYTYlBt9tZK7Z0BMSU3u5YVyx8RQSViAwpa/yK49EKEjEA/qEKzWURULnZ6mFWQpICe9iuPRwLDhZpaPFRSddkyE3YK8XDFYxPxmfuxAf1ZO056HdzzMiZICYHIfDXa+vhITQTznCq6u+m7KFa3Lbev/xr5c98IAX96hVFTjXza8sBlxIdj7GlTsGXdvpzg1aMKtVVbq4LCxatYjDnI9RH5JjZoVAkiwp/BZkpRobfmq31VU9urqG2g4+gFii0NhpP3Bx1HBNP7JESDI3Y5gEdJoIUhB0kc2kKJsw6W+r0FnTCdGTC180BW+8r71uWevBQqtzajSVh2uxRElGcmxatm5XJ7FTH/N37Oi/y2ryOJn+t2cLYcG0Nka5AQiEgtRJufvXbybQrga6epiV1hO8TwkrIgy4yBx/JCwAasO9ltX0WQhty0y2zZzml07V1brtE/pyNozg2N+TjjFUTP5gPrwrV8DKPjAQXirebNRulUGVOtQVC+DACXhwj9BSHXem+PpW9t6sw==
```

The line for `signers-old`, for v0.1.0 and v0.1.1:

```text
moveto-release namespaces="git" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB+aMkd6ssNtAUkGXUqXUN12KQBSp4HGxJAFmm34oJDg
```

### Why the key changed

NIST, which sets the US government's cryptography standards,
[disallows new signatures with Ed25519 after 2027](https://csrc.nist.gov/projects/crypto-transitions). That page replaces the
later dates in NIST's older drafts. Checking old signatures stays allowed. RSA has longer, but is a stopgap too, until git
hosting and key managers support a post-quantum key.
