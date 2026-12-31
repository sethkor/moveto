# Checking a release

This is optional. Installing moveto checks none of it.

To check a downloaded file's checksum and build provenance, use the commands in the [README](../README.md#install). This page
is about the release's tag.

## The tag

Each release's tag is signed with the maintainer's SSH key. Check it against a copy of the key that you keep yourself, not
one you fetched at the same time: a repository someone had taken over would show a key to match.

**The first time,** you have no copy yet. Take the key for that release from [below](#the-two-keys) and put its line in a file
`signers`. Compare its fingerprint, which `cut -d' ' -f3,4 signers | ssh-keygen -lf -` prints, with one from somewhere else
if you can, such as an older download. If you can't, you're trusting this repository as it is that day. Keep the file for
every later check.

Then, in a clone, with the `signers` file there:

```sh
git fetch --tags
git -c gpg.ssh.allowedSignersFile="$PWD/signers" -c gpg.program=false -c gpg.openpgp.program=false \
  -c gpg.x509.program=false verify-tag -v v0.1.0 && echo VERIFIED
```

It passed only if all of these are true:

- The last line is `VERIFIED`.
- A line says `Good "git" signature for moveto-release with`, then your key's fingerprint.
- The line starting with `tag` names the version you asked for.

**`Good "git" signature` alone isn't enough:** git also prints that for a key that isn't in your file, followed by
`No principal matched`. That's a failed check.

The three `false` settings make git refuse any other kind of signature, which it would check against your own keyring
instead of that file.

## The release key changes after v0.1.1

v0.1.1 is the last release signed with the old key. It also publishes the new one, so if you already trust the old key, you
can trust the new one:

| Releases | Key | Fingerprint |
|---|---|---|
| Up to v0.1.1 | Ed25519 | `SHA256:OoKfTqc/5zR//CwLUoqkW7/19oiu/SalEHuNLr5lckc` |
| Every later one | RSA, 4096 bits | `SHA256:c6fr2KnLd/+lYMFAci/5bNSbsH+n5wowTo22HGUNa0w` |

Take the new key from v0.1.1's signed tag, not from this page on GitHub:

1. Check the tag `v0.1.1` against your copy of the old key, as above. If that fails, stop: don't take the new key from it.
2. Rename your copy of the old key, `mv signers signers-old`, and use it only to check releases up to v0.1.1. The old key
   signs nothing after that, so a later release signed with it isn't genuine.
3. Run `git show v0.1.1:docs/verify-release.md`, and copy the `ssh-rsa` line it prints into a new `signers` file.

It changes because NIST, which sets the US government's cryptography standards,
[disallows new signatures with Ed25519 after 2027](https://csrc.nist.gov/projects/crypto-transitions). That page replaces the
later dates in NIST's older drafts. Checking old signatures stays allowed. RSA has longer, but is a stopgap too, until git
hosting and key managers support a post-quantum key.

### The two keys

The old key, for releases up to v0.1.1:

```text
moveto-release namespaces="git" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB+aMkd6ssNtAUkGXUqXUN12KQBSp4HGxJAFmm34oJDg
```

The new key, for every later one:

```text
moveto-release namespaces="git" ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDBmjTI1dXGeCP5D4QbLgj0JTquQjJMJJghQ9io14+gNkft08kQLzoFhqjUfegz+AkuACmiWeTqVdewsWBIgih0vE8ajNUMqLkcWqECpS70sHkwAG0R8MCaK86JxYWbOgIbQxb8gmYY1Sek20ay+oGSGv0PfGDNVyKyQYTYlBt9tZK7Z0BMSU3u5YVyx8RQSViAwpa/yK49EKEjEA/qEKzWURULnZ6mFWQpICe9iuPRwLDhZpaPFRSddkyE3YK8XDFYxPxmfuxAf1ZO056HdzzMiZICYHIfDXa+vhITQTznCq6u+m7KFa3Lbev/xr5c98IAX96hVFTjXza8sBlxIdj7GlTsGXdvpzg1aMKtVVbq4LCxatYjDnI9RH5JjZoVAkiwp/BZkpRobfmq31VU9urqG2g4+gFii0NhpP3Bx1HBNP7JESDI3Y5gEdJoIUhB0kc2kKJsw6W+r0FnTCdGTC180BW+8r71uWevBQqtzajSVh2uxRElGcmxatm5XJ7FTH/N37Oi/y2ryOJn+t2cLYcG0Nka5AQiEgtRJufvXbybQrga6epiV1hO8TwkrIgy4yBx/JCwAasO9ltX0WQhty0y2zZzml07V1brtE/pyNozg2N+TjjFUTP5gPrwrV8DKPjAQXirebNRulUGVOtQVC+DACXhwj9BSHXem+PpW9t6sw==
```
