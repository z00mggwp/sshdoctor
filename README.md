> **Note:** This project is no longer actively developed. The code and releases stay available.

# sshdoctor

[![CI](https://github.com/z00mggwp/sshdoctor/actions/workflows/ci.yml/badge.svg)](https://github.com/z00mggwp/sshdoctor/actions/workflows/ci.yml)

```text
Permission denied (publickey).
```

SSH does not say why, on purpose. The server knows. Run this there:

```console
$ sudo ./sshdoctor deploy --key "ssh-ed25519 AAAAC3Nza... me@laptop"
ok       sshd accepts keys
PROBLEM  others can write to /home/deploy (775), so sshd does not trust it
         Fix: chmod go-w /home/deploy
ok       your key is there: /home/deploy/.ssh/authorized_keys, line 2

1 found.
```

One shell script you can read, for every Linux. It **changes nothing**: it prints the commands, and you decide.

## Get it

You are locked out of SSH? Use the console of your hosting provider, or another user.

```sh
curl -fLO https://github.com/z00mggwp/sshdoctor/releases/latest/download/sshdoctor
less sshdoctor        # look at it first, it wants to run as root
sudo sh sshdoctor USER
```

## Use

```sh
sudo sh sshdoctor deploy
sudo sh sshdoctor deploy --key id_ed25519.pub      # is this key allowed?
sudo sh sshdoctor deploy --from 203.0.113.7        # for "Match Address" in the settings
sudo sh sshdoctor deploy --config /etc/ssh/sshd_config.new
```

The exit code is 0 when it finds no problem, 1 when it does, and 2 when it could not check.

## What it finds

- Files or folders that others can write to, or that belong to somebody else
- A key that is missing, cut into lines, half, in the format of PuTTY, or the private one by mistake
- A key type that the server does not accept any more
- `AllowUsers`, `DenyUsers`, `AllowGroups`, `DenyGroups`, `PermitRootLogin`, `PubkeyAuthentication`, `AuthenticationMethods`, also inside `Match` blocks
- `AuthorizedKeysFile` in another place
- Settings with a mistake, an expired account, a shell that does not exist

It asks `sshd` itself for the settings (`sshd -T`), so files in `sshd_config.d` count too.

**Every one of these is tested with a real server:** [tests/test.sh](tests/test.sh) breaks it, checks that the login really fails, and then that sshdoctor names the reason. This runs on Debian, Ubuntu, Alpine, Fedora and Rocky Linux.

## What it does not find

- Problems on your side, such as the wrong key being sent. When the server is fine, it shows the command to look at that.
- "Connection refused" or "timed out". Then you do not reach sshd at all: look at the firewall, the port, and whether it runs.
- Keys from `AuthorizedKeysCommand` and certificates.
- SELinux is only mentioned when it is on, and special rules in PAM are not read.

## Contributing

Something refused your key and sshdoctor did not know? That is the best kind of issue. See [CONTRIBUTING.md](CONTRIBUTING.md).

MIT license.
