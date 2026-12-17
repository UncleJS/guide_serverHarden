# Reference of immediate.sh

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](../LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

This page is for the persons who run `server/immediate.sh`, read its report or change the script.
For each step, it tells what the script examines, what the script changes with `--apply` and how the step is tested.
[Chapter 01](../01-immediate-steps.md) is the procedure. This page is the reference.
If chapter 01 and this page are different, the script does what this page tells.

## Table of Contents

- [Usage and output](#usage-and-output)
- [Step 0: Before you start](#step-0-before-you-start)
- [Step 1: Update all packages](#step-1-update-all-packages)
- [Step 2: Root password, time and host name](#step-2-root-password-time-and-host-name)
- [Step 3: Admin user with an SSH key](#step-3-admin-user-with-an-ssh-key)
- [Step 4: SSH daemon](#step-4-ssh-daemon)
- [Step 5: Unknown keys, users and agents](#step-5-unknown-keys-users-and-agents)
- [Step 6: Firewall](#step-6-firewall)
- [Step 7: Services that are not necessary](#step-7-services-that-are-not-necessary)
- [Step 8: Automatic security updates](#step-8-automatic-security-updates)
- [Step 9: SELinux or AppArmor](#step-9-selinux-or-apparmor)
- [Step 10: Journal, swap, `/tmp` and `/dev/shm`](#step-10-journal-swap-tmp-and-devshm)
- [Step 11: Optional: fail2ban](#step-11-optional-fail2ban)
- [Step 12: Backups](#step-12-backups)
- [How the tests run](#how-the-tests-run)
- [Not tested](#not-tested)

## Usage and output

Run the script as `root` on the server:

```bash
sudo ./server/immediate.sh [--apply] [--admin-user <name>] [--ssh-port <port>] [--only <n,n,...>] [-h|--help]
```

The options:

| Option | Function | Values that the script accepts |
|--------|----------|-------------------------------|
| `--apply` | Do the changes, with a confirmation before each change. | No value. |
| `--admin-user <name>` | The admin user of step 3. Steps 3 and 4 use it. Without it, step 4 does not change the SSH server. | A name that agrees with `^[a-z_][a-z0-9_-]{0,31}$`. The name `root` is refused. |
| `--ssh-port <port>` | SSH must use this port. Steps 4, 6 and 11 use it. | A number from 1 to 65535. |
| `--only <n,n,...>` | Do only these steps. The script does them in the sequence of their numbers. | Numbers from 0 to 11, with commas. The number 12 is refused: step 12 is manual work. |
| `-h`, `--help` | Show the help. | No value. |

The script also accepts the form `--option=value`.
The script examines `-h` and the usage before it examines the user, so these two operate without `root`.

**Steps.** Without `--only`, the script does steps 0 to 10. At the end, it prints one `INFO` line for step 11 with the line `Fix: <script> --only 11`.
Step 11 runs only with `--only`, for example `--only 11`.

**OS.** The script reads `/etc/os-release`:

| OS | What the script does |
|----|----------------------|
| AlmaLinux, Rocky Linux, RHEL, CentOS, Oracle Linux (or `ID_LIKE` with `rhel`) | The RHEL family. Versions 9 and 10 are tested. With a different version, the script prints a `NOTE` and continues. |
| Fedora Linux 44 and 45 | The RHEL family, with some changes for Fedora. A version below 44 stops the script. A version above 45 gives a `NOTE`. |
| Fedora Workstation | Fedora with `VARIANT_ID=workstation`, or with the file `/etc/systemd/system/display-manager.service`. The script does not disable the desktop services, and step 8 gives `WARN` in the place of `FAIL`. |
| Ubuntu 24.04 and 26.04 | The Ubuntu family. With a different version, the script prints a `NOTE` and continues. |
| Other OS | The script stops with exit code `1`. |

The group for `sudo` is `wheel` on the RHEL family and `sudo` on Ubuntu.
The unit of the SSH server is `sshd` on the RHEL family and `ssh` on Ubuntu.

**Report mode.** This is the default. The script changes nothing.

**Mode `--apply`.**

1. The script examines a step. For each item that is not `PASS` and that has a fix, it keeps the change.
2. Before each change, it asks: `Step <n>: <change>? [y/N]`. Only `y`, `Y` or `yes` starts the change. No answer (end of input) is `N`.
3. The changes of a step run after the step, before the subsequent step. A change does not read the terminal, except `passwd`.
4. The script adds `passwd` only if the input is a terminal. If not, it logs `'passwd ...' must have a terminal. Run it yourself.`
5. Before the script replaces or extends a file, it keeps a copy: `<file>.<yyyy-MM-dd_HH-mm-ss>.bak` (the time is UTC).
6. After each change, it logs `Step <n>: done.`, `Step <n>: done, a reboot is necessary: <text>` or `Step <n>: the change failed (exit code <n>).`
7. After all steps, it logs `Changes: X done, Y failed, Z not done (no confirmation).` If a reboot is necessary for done changes, the line adds `A reboot is necessary for R of the done changes.`
8. Then it logs `The report after the changes:` and does all steps again in report mode.

The script never reboots the server. Some changes are done, but only a reboot applies them: the line for `/tmp` in `/etc/fstab` (if the remount is not possible), the kernel command line of SELinux, and the first boot of SELinux after `Disabled`. Such a change counts as done, not as failed. At the end, the script logs `Changes that a reboot applies: R. Reboot the server: systemctl reboot. ...`

**Output.** Each result is one line on the standard output:

```text
PASS  step <n>: <text>
WARN  step <n>: <text>
FAIL  step <n>: <text>
INFO  step <n>: <text>
      Fix: <command or manual work>
```

| Result | What it tells |
|--------|---------|
| `PASS` | The item agrees with chapter 01. |
| `WARN` | The item can be a risk. Read the text and decide. |
| `FAIL` | The item does not agree with chapter 01. Correct it. |
| `INFO` | A value or a manual task. The script does not count it as a problem. |

A `Fix:` line follows the `WARN` items and the `FAIL` items, and some `INFO` items. Step 4 is different: the `FAIL` lines of the `sshd` values share one `Fix:` line after the group.
The log lines start with the time: `<yyyy-MM-dd HH:mm:ss> UTC <text>`. The first log line is `immediate.sh: mode report|apply. OS: <name>. Steps: <list>.`
The script writes the lines `ERROR:` and `NOTE:` on the standard error.

Then the script logs `Result: N PASS, N WARN, N FAIL, N INFO.` If one item is `FAIL`, the script also logs `Read the section of chapter 01 for each line FAIL. Then run the script again.` With `--apply`, if one change or more failed, it logs `Changes that failed: Y. ...`. If a reboot is necessary, it logs `Changes that a reboot applies: R. ...`.

**Exit codes.**

| Code | What it tells |
|------|---------|
| `0` | No item is `FAIL`. With `--apply`: no item is `FAIL` in the report after the changes, and no change failed. |
| `1` | One item or more is `FAIL`. With `--apply`: also if one change or more failed (`Y` in `Changes: X done, Y failed, ...` is more than `0`). Or the script stopped: you are not `root`, `/etc/os-release` cannot be read, the OS is not supported, or Fedora is below 44. |
| `2` | The usage is not correct. |

If a change is done but only a reboot applies it (`done, a reboot is necessary`), the exit code does not change.

[↑ Back to TOC](#table-of-contents)

## Step 0: Before you start

Chapter 01: [0. Before you start](../01-immediate-steps.md#0-before-you-start).

**Checks.** The script examines these items:

| Item | Command or file | Result |
|------|-----------------|--------|
| Type of virtualization | `systemd-detect-virt` and `systemd-detect-virt --container`. Without the command: the files `/run/.containerenv`, `/.dockerenv`, `/run/systemd/container`. | No value: `INFO`, find the type at the provider. `none`: `INFO` (bare metal). `openvz`, `lxc`, `lxc-libvirt`: `FAIL`, use a KVM VPS. A different container: `WARN`, run the script as `root` on the VPS. A VM type: `PASS`. |
| systemd | The directory `/run/systemd/system` and the command `systemctl` | Both: `PASS`. Else `WARN`. |
| Snapshot, console and cloud firewall | None | `INFO`: manual work at the provider. |
| Values to record | `ip -brief address` (without `lo`) and the ports of `sshd -T` | `INFO` with the addresses and the SSH ports. |

The step is the same on all OS.

**Fixes with --apply.** The step has no fix. The snapshot, the console and the cloud firewall are manual work at the provider.

**Tests.**

- `test-content.sh` runs the step in report mode on rocky10, rhel10, alma9, alma10, ubuntu2404, ubuntu2604, fedora44 and fedora45. In the container, the type is a container: the result is `WARN`. systemd does not operate: the result is `WARN`.
- Not tested: the `PASS` of a full VM, the `FAIL` of OpenVZ and LXC, bare metal.

[↑ Back to TOC](#table-of-contents)

## Step 1: Update all packages

Chapter 01: [1. Update all packages](../01-immediate-steps.md#1-update-all-packages).

**Checks.**

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| SSH keys of the admin user (first check) | `--admin-user`, `~/.ssh/authorized_keys`, the same test as step 4 (`user_key_problem`: owner, modes, `AuthorizedKeysFile`) | No `--admin-user`: `WARN`. The user does not exist, has no key, or `sshd` refuses the key: `FAIL`. One key: `WARN`, add a second key. Two keys or more: `PASS`. No fix: only you have the public key. | All |
| Updates | `timeout 900 dnf -q check-update` | Exit code 0: `PASS`. Exit code 100: `FAIL`, with the number of packages. Other code: `WARN`. | RHEL family, Fedora |
| Package lists | `/var/lib/apt/lists/*_Packages*` | No list: `FAIL`. | Ubuntu |
| Updates | `apt-get -s full-upgrade`: the number of `Inst` lines | 0: `PASS`. More: `FAIL`, with the number and the date (UTC) of the lists. The script uses the lists on the server. It does not run `apt-get update` in report mode. | Ubuntu |
| Reboot after updates | `needs-restarting -r` (package `dnf-utils`) | Exit code 0: `PASS`. Exit code 1: `WARN`, reboot. Other code: `WARN`. No command: `INFO`. | RHEL family |
| Reboot after updates | `dnf needs-restarting -r` (package `dnf5-plugins`) | The same as the line above. | Fedora |
| Reboot after updates | `/var/run/reboot-required` | The file exists: `WARN`. Else `PASS`. | Ubuntu |

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Updates (RHEL family, Fedora) | `dnf -y upgrade` | Only if the result is `FAIL`. |
| Updates (Ubuntu) | `apt-get update`, then `DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold full-upgrade` | Only if the result is `FAIL`. The options keep the configuration files that you changed. |
| Command for the reboot test | `dnf install -y dnf-utils` (Fedora: `dnf5-plugins`) | Only if the command is not installed. |

Manual work: the reboot. The `Fix:` line gives `systemctl reboot`. The script never reboots.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS. The test image of Ubuntu has no package lists: the result is `FAIL`, and `/etc` does not change.
- `--apply` on AlmaLinux 9 and 10 and Fedora 44 (systemd containers): `dnf upgrade` ran. A second run on AlmaLinux 9 and Fedora 44 made no changes.
- Not tested: a reboot after the updates.

[↑ Back to TOC](#table-of-contents)

## Step 2: Root password, time and host name

Chapter 01: [2. Root password, time and host name](../01-immediate-steps.md#2-root-password-time-and-host-name).

**Checks.**

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| Password of `root` | `getent shadow root` | Set: `INFO`. Locked (`!` or `*`): `WARN`. Empty: `FAIL`. Unknown: `WARN`. | All |
| Time zone | `timedatectl show -p Timezone --value`. Without systemd: the link `/etc/localtime`. No link: `UTC`. | `UTC`, `Etc/UTC`, `UCT`, `Universal` or `Zulu`: `PASS`. Else `FAIL`. | All |
| Time service | The units `chronyd`, `systemd-timesyncd`, `ntpd` | No unit is active: `FAIL`. More than one: `WARN`. One, and `NTPSynchronized=yes`: `PASS`. One, not synchronized: `WARN`. | RHEL family, Fedora |
| Time service | The units `chrony`, `systemd-timesyncd`, `ntpsec` | The same as the line above. | Ubuntu |
| Time service without systemd | None | `INFO`: the script cannot examine the units. | All |
| Host name | `hostname` | Empty or `localhost...`: `WARN`. Else `PASS`. | All |
| Host name in `/etc/hosts` | `getent hosts <name>` | Found: `PASS`. Else `WARN`. | All |

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Password of `root` | `passwd root` | Only if the input is a terminal. For `INFO` (set), `WARN` (locked) and `FAIL` (empty). |
| Time zone | `timedatectl set-timezone UTC`. Without `timedatectl`: `ln -sf ../usr/share/zoneinfo/UTC /etc/localtime`. | Only if the result is `FAIL`. |
| Time service (RHEL family, Fedora) | Install `chrony`, then `systemctl enable --now chronyd`. The unit must be active after 3 seconds. | Only if no unit is active. |
| Time service (Ubuntu 24.04) | Install `systemd-timesyncd` if its unit does not exist. Then `timedatectl set-ntp true`. The unit must be active. | Only if no unit is active. |
| Time service (Ubuntu 26.04) | Install `chrony`, then `systemctl enable --now chrony`. | Only if no unit is active. |
| Host name in `/etc/hosts` | Add the line `127.0.1.1  <name>` at the end of `/etc/hosts`. | Only if `getent hosts` does not find the name. Before the change, the script keeps a `.bak` copy of `/etc/hosts`. |

Manual work: the host name (`hostnamectl set-hostname <name>`). If more than one time service is active, disable all of them but one.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS. Without systemd, the time service gives `INFO`.
- `--apply` in systemd containers: the time service did not start on AlmaLinux 9 and 10, Ubuntu 26.04 and Fedora 44. A container cannot set the clock (for example, `chronyd` has `ConditionCapability=CAP_SYS_TIME`). The script reports these changes as failed.
- `--apply --only 2` on AlmaLinux 9 and Ubuntu 24.04: the time service failed. The script gave `Changes that failed: 1` and exit code 1. On Ubuntu 24.04, the script added the line to `/etc/hosts` and kept the copy `/etc/hosts.<yyyy-MM-dd_HH-mm-ss>.bak`.
- Not tested: `passwd` on a terminal, a time service that synchronizes, a change of the time zone on a server.

[↑ Back to TOC](#table-of-contents)

## Step 3: Admin user with an SSH key

Chapter 01: [3. Admin user with an SSH key](../01-immediate-steps.md#3-admin-user-with-an-ssh-key).

**Checks.**

| Item | Command or file | Result |
|------|-----------------|--------|
| `sudo` | The command `sudo` | Installed: `PASS`. Else `FAIL`. |
| Admin user given | `--admin-user` | No option: `WARN` with the members of the group `wheel` or `sudo`. The step stops here. |
| User exists | `id <user>` | No user: `FAIL`. The step stops here. |
| Group | The groups of the user | In `wheel` (RHEL family, Fedora) or `sudo` (Ubuntu): `PASS`. Else `FAIL`. |
| Password | `getent shadow <user>` | Set: `PASS`. Else `FAIL`. `sudo` asks for this password. |
| SSH key | `~<user>/.ssh/authorized_keys`: a line that is not a comment | A key: `PASS`. Else `FAIL`. |
| Owner and mode | `~<user>/.ssh` and `authorized_keys` | Owner `<user>`, mode `700` and `600`: `PASS`. Else `WARN`. Only if `~/.ssh` exists. |
| Home directory | The mode of `~<user>` | The group and other users cannot write: `PASS`. Else `WARN`. `sshd` refuses the key (`StrictModes`). |
| Login test | None | `INFO`: log in with the key and run `sudo -v`. |

The step is the same on all OS, but the group is different.

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| `sudo` | Install the package `sudo` | Only if it is not installed. |
| User | `useradd -m -s /bin/bash -G <group> <user>`, then `passwd <user>` | Only if the user does not exist. `passwd` runs only on a terminal. |
| Group | `usermod -aG <group> <user>` | Only if the user is not in the group. |
| Password | `passwd <user>` | Only on a terminal. |
| Owner and mode | `chown <user>:<primary group>` and `chmod 0700` on `~/.ssh`; `chmod 0600` on `authorized_keys`; `restorecon -R ~/.ssh` if the command exists | Only if the result is `WARN`. The `chown` is not recursive. The `Fix:` line gives the same commands. |
| Home directory | `chmod go-w ~<user>` | Only if the result is `WARN`. |

Manual work: the SSH key. Copy it from your computer with `ssh-copy-id`. Then test the login and `sudo -v`.

**Tests.**

- `test-content.sh` runs the step in report mode without `--admin-user`: the result is `WARN`.
- `--apply` on AlmaLinux 9: the modes of `.ssh` were set.
- `--apply --only 3` on AlmaLinux 9 and Ubuntu 24.04, with a `chown` that fails: the result was `WARN`, and the script gave `Changes that failed: 1` and exit code 1.
- Fedora 44, `--apply`: the admin user was in `wheel`, with a password and an ed25519 key.
- Not tested: a real SSH login with the key, `passwd` on a terminal.

[↑ Back to TOC](#table-of-contents)

## Step 4: SSH daemon

Chapter 01: [4. SSH daemon](../01-immediate-steps.md#4-ssh-daemon) and [Optional: a different SSH port](../01-immediate-steps.md#optional-a-different-ssh-port).

The script writes its values in `/etc/ssh/sshd_config.d/01-hardening.conf`.

**Checks.**

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| SSH server installed | The command `sshd` | Not installed: `INFO`. The step stops. The script does not install an SSH server. | All |
| SSH server active | The units `sshd` and `sshd.socket` | Not active: `INFO`. The script examines the configuration. It does not start `sshd`. | RHEL family, Fedora, with systemd |
| `Include` line | `/etc/ssh/sshd_config` has `Include /etc/ssh/sshd_config.d/*.conf` | Found: `PASS`. Else `FAIL` (manual work). Without the line, `01-hardening.conf` has no effect, and `--apply` does not write it. | All |
| `/run/sshd` | The directory | Does not exist: `WARN`. `sshd -T` stops without it. | Ubuntu |
| `PermitRootLogin` | `sshd -T` | `no`: `PASS`. Else `FAIL`. | All |
| `PasswordAuthentication` | `sshd -T` | `no`: `PASS`. Else `FAIL`. | All |
| `KbdInteractiveAuthentication` | `sshd -T` | `no`: `PASS`. Else `FAIL`. | All |
| `MaxAuthTries` | `sshd -T` | 4 or less: `PASS`. Else `FAIL`. | All |
| `AllowUsers` | `sshd -T` | With `--admin-user`: the user is in the list, `PASS`, else `FAIL`. Without it: `PASS` if a user of the list has a key and is in the group for `sudo`, else `FAIL`. | All |
| Port | `sshd -T` | Only with `--ssh-port`: `sshd` uses the port, `PASS`, else `FAIL`. | All |
| Old port | `sshd -T` | Only with `--ssh-port` and a `PASS` for the port: `sshd` also uses other ports, `INFO`. Remove them after a login on the new port operates. | All |
| Files before the drop-in | `/etc/ssh/sshd_config.d/*.conf` that sort before `01-hardening.conf` and set `PermitRootLogin` other than `no`, `PasswordAuthentication`, `KbdInteractiveAuthentication` or `ChallengeResponseAuthentication` `yes`, or `MaxAuthTries` above 4 (lines before the first `Match`) | `FAIL` for each such file, with the settings (`Key value`, `Key=value` or `Key = value`). `sshd` uses the first value that it reads. The files of the remediation of chapter 02 (`PermitRootLogin no`) are not a problem. | All |
| `sshd -T` error | `sshd -T` | An error: `FAIL`. | All |
| Port number | `--ssh-port` | Only for a port that is not 22. 1024 or more: `WARN`. | All |
| SELinux label of the port | `semanage port -l` (`ssh_port_t`) | Only for a port that is not 22, and if SELinux is on: label `PASS`, else `FAIL`. | RHEL family, Fedora |
| Mode of the drop-in | `01-hardening.conf` | `600`: `PASS`. Else `WARN`. Only if the file exists. | All |
| cloud-init | `/etc/cloud/cloud.cfg.d/99-hardening.cfg` has the lines `ssh_pwauth: false` and `disable_root: true` | Both: `PASS`. Else `FAIL`. Only if `/etc/cloud/cloud.cfg.d` exists. | All |

A Fedora Workstation has no active `sshd`. The step gives `INFO`, and the script does not start `sshd`.

**Fixes with --apply.** The script does the changes in this sequence:

| Item | Change | Conditions |
|------|--------|------------|
| `/run/sshd` | `mkdir -p /run/sshd` | Ubuntu, if it does not exist. |
| Mode of the drop-in | `chmod 0600 /etc/ssh/sshd_config.d/01-hardening.conf` | If the mode is not `600`. |
| cloud-init | Write `/etc/cloud/cloud.cfg.d/99-hardening.cfg`, mode `0644`, with `ssh_pwauth: false` and `disable_root: true` | If the result is `FAIL`. |
| SELinux label | Install `policycoreutils-python-utils`. Then `semanage port -a -t ssh_port_t -p tcp <port>`, or `-m` if the port has a different label. | A port that is not 22, SELinux on, and no label. One `sshd` item or more is `FAIL`, and no refusal applies. |
| Firewall | Open the port (the change of step 6) | `--ssh-port` is given, the firewall is active, and it does not permit the port. One `sshd` item or more is `FAIL`, and no refusal applies. |
| Drop-in | Write `01-hardening.conf` (see below), then `sshd -t`, then load the configuration. | One `sshd` item or more is `FAIL`, and no refusal applies. The script examines the refusals again before the write. It also examines each port that `sshd` opens after the change and not before: the port must have the SELinux label (not for 22, SELinux on), and the active firewall must permit it. If not, the change fails and the file does not change. |

The script writes these lines in `01-hardening.conf`, mode `0600`:

```text
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
MaxAuthTries 4
AllowUsers <admin user> <the users of AllowUsers in the file now>
Port 22
Port <port>
```

- `Port` comes from `--ssh-port`, if it is not 22. Without `--ssh-port`, the script keeps the `Port` lines of the file. With `--ssh-port 22`, it removes them.
- A move to a new port (the file has no line `Port <port>`): the script keeps the `Port` lines of the file and adds `Port <port>`. If the file has no `Port` line and no other file of `sshd` has one, `sshd` uses the port 22 now. Then the script also writes `Port 22`. Thus the SSH session stays possible on the old port. The script does not remove the old port. Remove the line yourself after a login on the new port operates (chapter 01, [Optional: a different SSH port](../01-immediate-steps.md#optional-a-different-ssh-port)). If the file already has `Port <port>`, the script keeps all `Port` lines of the file.
- A file of the row "Files before the drop-in": after the write of `01-hardening.conf`, the script copies the file to `<file>.<yyyy-MM-dd_HH-mm-ss>.bak` and puts the text `# immediate.sh <stamp> UTC, step 4:` and a space before each weak line (before the first `Match`). The other lines stay, for example `Port` and `ListenAddress`. The script reads `Key value`, `Key=value` and `Key = value`. If a package owns the file (`rpm -qf` on the RHEL family and Fedora, `dpkg -S` on Ubuntu), the script does not change it, does not write `01-hardening.conf`, and the change fails.
- After the reload, the script examines `sshd -T` again. If `PermitRootLogin`, `PasswordAuthentication`, `KbdInteractiveAuthentication` or `MaxAuthTries` still have a weak value (for example from `/etc/ssh/sshd_config` before its `Include` line), the change fails: the script puts back the changed files and the old `01-hardening.conf` before the reload. The SSH server does not change.
- Before the write, the script keeps a `.bak` copy. If the copy, the write, the mode, `mkdir -p /run/sshd` (Ubuntu) or `sshd -t` fails, it puts back the copy (or removes the new file). The change fails. If the script cannot put back the copy, it logs `ERROR` and the command that puts it back.
- To load the configuration: on Ubuntu, if the port changed and `ssh.socket` is enabled, the script runs `systemctl daemon-reload` and `systemctl restart ssh.socket`. Else, if the unit `sshd` or `ssh` is active, it runs `systemctl reload`. If no unit is active, it logs the start command. It does not start the unit.

**Refusals.** The script does not change `sshd`, the SELinux label or the firewall port if one of these conditions applies. It logs `Step 4: the script does not change the SSH server. <reason>`.

- `/etc/ssh/sshd_config` has no `Include /etc/ssh/sshd_config.d/*.conf` line. Without it, `01-hardening.conf` has no effect. The script does not add the line: the line can activate other files in `sshd_config.d`, and these files can change the values. `sshd -t` examines only the syntax. It does not show that a login with the key operates.
- `--admin-user` is not given.
- The admin user does not exist.
- The admin user has no SSH key that `sshd` can use: no key line in `~/.ssh/authorized_keys`; the group or other users can write to the home directory, `~/.ssh` or `authorized_keys`; a different user owns `~/.ssh` or `authorized_keys`, or the home directory (`root` is permitted for the home directory); or `AuthorizedKeysFile` of `sshd -T -C user=<user>,host=localhost,addr=127.0.0.1` does not contain `~/.ssh/authorized_keys`. The script examines `AuthorizedKeysFile` only if that command operates.
- `~/.ssh` of the admin user does not have the mode `700`.
- The admin user is not in the group `wheel` or `sudo`.
- The admin user has no password.

The changes for `/run/sshd`, the mode and cloud-init occur also after a refusal.

Manual work: the `Include` line, files before the drop-in that a package owns, and weak values in `/etc/ssh/sshd_config` before the `Include` line. For the `Include` line: examine the files in `/etc/ssh/sshd_config.d/`, add the line at the top of `/etc/ssh/sshd_config`, run `sshd -t`, then run the script again.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS (the image has `openssh-server` and host keys from `ssh-keygen -A`).
- AlmaLinux 9, `--apply`: the drop-in was written, `sshd -t` and the reload passed. All items of step 4 were `PASS` in the report after the changes.
- AlmaLinux 10, with an admin user without a key: the script refused the change.
- Ubuntu 24.04, `--ssh-port 2222`: the script made `/run/sshd` and wrote `Port 2222`. It restarted `ssh.socket`, and `sshd` listened on `0.0.0.0:2222` and `[::]:2222`.
- Fedora 44: after the change, `sshd -T` gave `permitrootlogin no`, `passwordauthentication no`, `maxauthtries 4`, `allowusers gshadmin`. A file `01-permitrootlogin.conf` with `yes` did not win.
- Fedora Workstation (simulated: `VARIANT_ID=workstation`, `sshd` disabled): `sshd` stayed disabled.
- AlmaLinux 9 and Ubuntu 24.04, `Include` line removed, `--apply --only 4 --admin-user admin` (the user has a key, a password and the group): the script refused the change and did not write `01-hardening.conf`. On Ubuntu 24.04, the change for `/run/sshd` occurred. Exit code 1 (the `Include` item stays `FAIL`).
- The same test with the `Include` line: the script wrote `01-hardening.conf`. All items of step 4 were `PASS`, exit code 0.
- AlmaLinux 9 and Ubuntu 24.04, `--apply --only 4 --admin-user admin --ssh-port 2222`: the script wrote `Port 22` and `Port 2222`, and `sshd -T` gave both ports. The report after the change gave `PASS` for the port and `INFO` for the port 22, with no `FAIL`. After the line `Port 22` was removed, a new run kept only `Port 2222`.
- AlmaLinux 9 and Ubuntu 24.04: the script refused the change for a home directory with the mode `777`, for `authorized_keys` with the mode `666`, and for an `AuthorizedKeysFile` in `/etc/ssh/keys`. With a bad drop-in that sorts after `01-hardening.conf`, `sshd -t` failed and the script put back the old file.
- AlmaLinux 9, with a simulated active `firewalld` that does not permit `2223/tcp`: the change of the firewall was not accepted. The script did not write `01-hardening.conf`, and the change failed.
- Not tested: a real SSH login with the key, `semanage` for a port, a different port on the RHEL family with SELinux on, the cloud-init file on a real cloud server.

[↑ Back to TOC](#table-of-contents)

## Step 5: Unknown keys, users and agents

Chapter 01: [5. Unknown keys, users and agents](../01-immediate-steps.md#5-unknown-keys-users-and-agents).

**Checks.**

| Item | Command or file | Result |
|------|-----------------|--------|
| Keys of `root` | `/root/.ssh/authorized_keys` | One key or more: `WARN`. |
| Other users with UID 0 | `/etc/passwd` | A user that is not `root`: `FAIL`. |
| Users with a login shell | `/etc/passwd`: UID 1000 or more, not 65534, not the admin user, a shell that is not `nologin`, `false` or empty | Each user: `WARN` (`Fix: userdel -r <user>`). |
| Keys of the users | `~/.ssh/authorized_keys` of each user | `INFO` with the number of keys. |
| `NOPASSWD` | `/etc/sudoers` and `/etc/sudoers.d/*`, lines that are not comments | Found: `WARN`. Else `PASS`. |
| Services | `systemctl list-units --type=service --state=running` | `INFO` with the number. Without systemd: `INFO`. |

The step is the same on all OS.

**Fixes with --apply.** The step is report only. The script removes no key, user or agent. You decide what to remove.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS.
- Not tested: a server of a provider with its agents and keys.

[↑ Back to TOC](#table-of-contents)

## Step 6: Firewall

Chapter 01: [6. Firewall](../01-immediate-steps.md#6-firewall).

The firewall is `firewalld` on the RHEL family and Fedora, and `ufw` on Ubuntu.
The SSH ports are the ports of `sshd -T` and the port of `--ssh-port`.

**Checks.**

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| Package | `firewall-cmd` | Not installed: `FAIL`. | RHEL family, Fedora |
| Package | `ufw` | Not installed: `FAIL`. | Ubuntu |
| IPv6 | `/etc/default/ufw` has `IPV6=yes` | Found: `PASS`. Else `FAIL`. | Ubuntu |
| Defaults | `DEFAULT_INPUT_POLICY` and `DEFAULT_OUTPUT_POLICY` in `/etc/default/ufw` | `DROP` or `REJECT`, and `ACCEPT`: `PASS`. Else `FAIL`. | Ubuntu |
| No SSH server | None | No `sshd` and no `--ssh-port`: `INFO`. | All |
| SSH ports | The permanent rules of the default zone (`firewall-offline-cmd` if `firewalld` does not operate). Port 22 is the service `ssh`. | Each port: permitted, `PASS`, else `FAIL`. | RHEL family, Fedora |
| SSH ports | `ufw show added`: `allow` or `limit` with the port, or `OpenSSH` for port 22 | Each port: permitted, `PASS`, else `FAIL`. | Ubuntu |
| Firewall active | `firewall-cmd --state` or `ufw status` | Active: `PASS`. Else `FAIL`. | All |
| Port ranges | The ports of the default zone | A range: `WARN`. | RHEL family, Fedora |
| `tailoring/firewall.allow` | Each line that is not a comment: `<port>/tcp` or `<port>/udp`, port 1 to 65535 | A line that is not valid: `FAIL`. The script does not do the other checks of this list. | All |
| Only SSH and the listed ports | The services, ports, protocols and source ports of the default zone (permanent) | An item that is not SSH and not in `firewall.allow`, for example `cockpit`, `dhcpv6-client` or `mdns`: `FAIL`. | RHEL family, Fedora |
| Only SSH and the listed ports | `ufw show added`: the `allow` and `limit` rules | A rule that is not SSH and not `allow <port>/<proto>` of `firewall.allow`: `FAIL`. `deny` rules are not examined. | Ubuntu |
| Listed ports | `firewall.allow` against the ports of the zone or the rules of ufw | A port that the firewall does not permit: `FAIL`. All correct: `PASS`. | All |
| Forward ports, rich rules | `--list-forward-ports`, `--list-rich-rules` of the default zone | Found: `INFO`. The script does not change them (chapter 04). | RHEL family, Fedora |

On Fedora Workstation, the default zone is `FedoraWorkstation`. It opens the ports `1025-65535`, so the result is `WARN`.

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Package | Install `firewalld` or `ufw` | Not installed. |
| IPv6 | Keep a `.bak` copy of `/etc/default/ufw`. Then `sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw`, or add the line `IPV6=yes` if the file has no line `IPV6=`. If `ufw` is active: `ufw reload`. | Ubuntu, `FAIL`. The change fails if the file does not contain `IPV6=yes` after the change. |
| SSH port (RHEL family, Fedora) | `firewalld` active: `firewall-cmd --permanent --add-service=ssh` (port 22) or `--add-port=<port>/tcp`, then `firewall-cmd --reload`. Not active: `firewall-offline-cmd` with the same option. | Each port that is `FAIL`. |
| SSH port (Ubuntu) | `ufw allow OpenSSH` (port 22, if the app profile exists), else `ufw allow <port>/tcp` | Each port that is `FAIL`. |
| Defaults | `ufw default deny incoming && ufw default allow outgoing` | Ubuntu, `FAIL`. This change comes after the changes of the SSH ports. If `ufw` is active, the script refuses if `sshd -T` stops with an error or if an SSH port is not permitted. |
| Start the firewall | `systemctl enable --now firewalld`, or `ufw --force enable` | The script refuses if `sshd -T` stops with an error (`sshd` installed) or if an SSH port is not permitted. |
| Zone `FedoraWorkstation` | Add the SSH rules to the zone `public`, `firewall-cmd --reload`, then `firewall-cmd --set-default-zone=public` | Fedora, if the default zone is `FedoraWorkstation` and it has a port range. The script refuses if `sshd -T` stops with an error (`sshd` installed). |
| Only SSH and the listed ports | Add each port of `firewall.allow` that is missing. Then remove each other item. firewalld active: `firewall-cmd --permanent --zone=<zone> --remove-service=<name>` (`--remove-port`, `--remove-protocol`, `--remove-source-port`), then `firewall-cmd --reload`. Not active: `firewall-offline-cmd --zone=<zone> --remove-service-from-zone=<name>`, `--remove-port`, `--remove-protocol`, `--remove-source-port`. ufw: `ufw allow <port>/<proto>` and `ufw --force delete <rule>` (without the comment). ufw rules with a port list, a port range or special characters: the script shows them, the work is manual. | A `FAIL` of the two checks above. If `firewalld` or `ufw` was not installed, the script also adds this change. The script refuses if the rules do not permit SSH now, if `sshd -T` stops with an error, or if `firewall.allow` has a line that is not valid. firewalld: the script reloads only if the permanent rules permit SSH after the change. Only the default zone. |

Manual work: port ranges in a zone that is not `FedoraWorkstation`. Also the cloud firewall of the provider (step 0).

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS.
- Rocky Linux 10.3 (VM, `firewalld` active), `--apply --only 6,7`: the zone had `cockpit`, `dhcpv6-client`, `mdns` and `8080/tcp`, and `firewall.allow` had `8443/tcp`. The script added `8443/tcp` and removed the other four items. Then the zone had `ssh` and `8443/tcp` only. A new SSH login operated.
- Rocky Linux 10 (container, `firewalld` not active, `firewall-offline-cmd`): the script added `8443/tcp` and removed `cockpit`, `dhcpv6-client`, `mdns`, `9090/tcp`, the protocol `icmp` and the source port `1234/udp`. It kept the forward port.
- Ubuntu 24.04 (container with `NET_ADMIN`): the script removed `allow 8080/tcp`, `allow 5353/udp` (with a comment) and `limit 9000/tcp`. It kept `allow OpenSSH`, `allow 8443/tcp comment '...'` (in `firewall.allow`), `allow in on lo`, `allow out 53/udp` and `deny 3306/tcp`. It showed `allow 80,443/tcp` as manual work.
- AlmaLinux 9 and 10, `--apply`: the script installed `firewalld`, added the SSH rule and removed `cockpit`. `firewalld` did not start in the container. The script reports this change as failed.
- Ubuntu 24.04, `--ssh-port 2222`: the script installed `ufw`, set the defaults, and permitted `2222` and `22`. `ufw enable` failed in the container.
- Fedora 44: the script set the default zone `public`, with SSH.
- Ubuntu 24.04, `--apply --only 6` with `DEFAULT_INPUT_POLICY="ACCEPT"`: the script asked for the SSH rule first, then for the defaults. Without a line `IPV6=` in `/etc/default/ufw`, the script kept a `.bak` copy and added `IPV6=yes`.
- Ubuntu 24.04, with a bad option in a file of `sshd_config.d`: `sshd -T` stopped with an error, and the script did not start `ufw`.
- Not tested: a firewall that operates on a server, a lockout test from a second computer.

[↑ Back to TOC](#table-of-contents)

## Step 7: Services that are not necessary

Chapter 01: [7. Services that are not necessary](../01-immediate-steps.md#7-services-that-are-not-necessary).

**Checks.**

| Item | Command or file | Result |
|------|-----------------|--------|
| Cockpit installed | The unit `cockpit.socket` exists | Not installed: `FAIL`. |
| Cockpit address | `systemctl show -p Listen cockpit.socket`, and `ss -Hltn 'sport = :9090'` | Only `127.0.0.1:9090` in both: `PASS`. Else `FAIL`. |
| Cockpit active | `cockpit.socket` | Enabled and active: `PASS`. Else `FAIL`. |
| `rpcbind` | `rpcbind.socket`, `rpcbind.service` | Enabled or active: `WARN`. Do not disable it for NFS version 3. |
| `avahi-daemon` | `avahi-daemon.socket`, `avahi-daemon.service` | Enabled or active: `WARN`. On a Fedora desktop: `INFO`. |
| `cups` | `cups.socket`, `cups.path`, `cups.service` | Enabled or active: `WARN`. On a Fedora desktop: `INFO`. |
| No unit | The three groups `rpcbind`, `avahi-daemon` and `cups` | No unit is enabled or active: `PASS`. |
| Without systemd | None | `INFO`: the script cannot examine the units. |
| Mail server | `ss -Htuln`: TCP port 25 on an address that is not loopback | Found: `WARN`. Else `PASS`. |
| Other open sockets | `ss -Htuln`, without loopback and the SSH ports | Found: `INFO` (`Fix: ss -tulpn`). |
| `ss` | The command | Not installed: `INFO`. The step stops. |

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Cockpit | Install `cockpit` if necessary (RHEL family: `dnf -y --setopt=install_weak_deps=False install cockpit`; Ubuntu: `apt-get install --no-install-recommends cockpit`). Write `/etc/systemd/system/cockpit.socket.d/10-hardening.conf` (`ListenStream=` and `ListenStream=127.0.0.1:9090`), `systemctl daemon-reload`, restart `cockpit.socket` if its real socket is not only `127.0.0.1:9090`, then `systemctl enable --now cockpit.socket`. | A Cockpit item is `FAIL`. The change fails if the unit or the real socket is not only `127.0.0.1:9090` after the change. |
| Units | `systemctl disable --now <units>` | Each group that is `WARN`. Not on a Fedora desktop for `avahi-daemon` and `cups`. |
| Mail server | `systemctl disable --now postfix` | Only if `postfix` is active. |

Manual work: a mail server that is not `postfix`, and each other open socket.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS. Without systemd, the units give `INFO`.
- Fedora Workstation (simulated, `avahi-daemon` and `cups` on): the units stayed on, with `INFO`.
- Rocky Linux 10.3 (VM): `cockpit.socket` on `[::]:9090`. The script wrote the drop-in and restarted the socket. Then `ss` showed `127.0.0.1:9090` only, and Cockpit replied through the loopback address. Also: after a `daemon-reload` without a restart, the unit showed `127.0.0.1:9090` but no socket listened. The script showed `FAIL` and the change restarted the socket.
- Not tested: the `postfix` change, an MTA that is not `postfix`, the installation of Cockpit on Ubuntu.

[↑ Back to TOC](#table-of-contents)

## Step 8: Automatic security updates

Chapter 01: [8. Automatic security updates](../01-immediate-steps.md#8-automatic-security-updates).

**Checks (RHEL family and Fedora).**

| Item | Command or file | Result |
|------|-----------------|--------|
| Desktop | `is_desktop` | Fedora desktop: `INFO` about GNOME Software. The other lines of this table give `WARN` in the place of `FAIL`. |
| Package | `dnf-automatic` (RHEL family), `dnf5-plugin-automatic` (Fedora) | Installed: `PASS`. Else `FAIL`. |
| Configuration | `/etc/dnf/automatic.conf` has `upgrade_type = security` and `apply_updates = yes` | Both: `PASS`. Else `FAIL`. |
| Timer | `dnf-automatic.timer` (RHEL family), `dnf5-automatic.timer` (Fedora) | Enabled and active: `PASS`. Else `FAIL`. |
| Other timers | `dnf-automatic-install.timer`, `dnf-automatic-download.timer`, `dnf-automatic-notifyonly.timer` | Enabled: `WARN`. |
| Without systemd | None | `INFO` for the timers. |

**Checks (Ubuntu).**

| Item | Command or file | Result |
|------|-----------------|--------|
| Package | `unattended-upgrades` | Installed: `PASS`. Else `FAIL`. |
| Configuration | `apt-config dump`: `APT::Periodic::Update-Package-Lists` and `APT::Periodic::Unattended-Upgrade` | Both `1`: `PASS`. Else `FAIL`. |
| Timers | `apt-daily.timer`, `apt-daily-upgrade.timer` | Enabled: `PASS`. Else `FAIL`. |

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Package | Install the package of the OS | Not installed. |
| Configuration (RHEL family, Fedora) | Fedora: if `/etc/dnf/automatic.conf` does not exist, `install -m 0644 /usr/share/dnf5/dnf5-plugins/automatic.conf /etc/dnf/automatic.conf`. Then a `.bak` copy, and `sed` sets `upgrade_type = security` and `apply_updates = yes`. | `FAIL`. The change fails if the file has no such lines. |
| Timer | `systemctl enable --now <timer>`. The timer must be active after 3 seconds. | `FAIL`. |
| Other timers | `systemctl disable --now <timers>` | `WARN`. |
| Configuration (Ubuntu) | Write `/etc/apt/apt.conf.d/20auto-upgrades`, mode `0644`: `APT::Periodic::Update-Package-Lists "1";` and `APT::Periodic::Unattended-Upgrade "1";` | `FAIL`. |
| Timers (Ubuntu) | `systemctl enable --now apt-daily.timer apt-daily-upgrade.timer` | `FAIL`. |

Manual work: the automatic updates of GNOME Software on a Fedora desktop.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS.
- AlmaLinux 9 and 10, `--apply`: the script wrote the configuration and started `dnf-automatic.timer`.
- Fedora 44, `--apply`: the script installed `dnf5-plugin-automatic`, copied the configuration from `/usr/share/dnf5/dnf5-plugins/automatic.conf` and started `dnf5-automatic.timer`.
- Ubuntu 24.04 and 26.04, `--apply`: the script installed and configured `unattended-upgrades`.
- Fedora Workstation (simulated): the step gave `WARN` in the place of `FAIL`.
- Not tested: an automatic update that occurs on a server, the GNOME Software settings.

[↑ Back to TOC](#table-of-contents)

## Step 9: SELinux or AppArmor

Chapter 01: [9. SELinux or AppArmor](../01-immediate-steps.md#9-selinux-or-apparmor).

**Checks.** In a container, the step gives `INFO` and the script does not examine SELinux or AppArmor. They are functions of the host kernel.

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| `getenforce` | The command | Not installed: `FAIL`. The step stops. | RHEL family, Fedora |
| Mode now | `getenforce` | `Enforcing`: `PASS`. `Permissive`: `FAIL`. `Disabled`: `FAIL`, and the step stops. `Disabled`, but the change from `Disabled` is done (`/.autorelabel` exists, `SELINUX=permissive` or `enforcing`, and `grubby --info=DEFAULT` has no `selinux=` or `enforcing=`): `WARN`, a reboot is necessary, and the step stops. | RHEL family, Fedora |
| Mode at boot | `SELINUX=` in `/etc/selinux/config` | `enforcing`: `PASS`. Else `FAIL` (only if the mode now is `Enforcing`). | RHEL family, Fedora |
| Kernel arguments | `/proc/cmdline` has `selinux=` or `enforcing=` | Found: `FAIL`. Found, but `grubby --info=DEFAULT` does not have them: `WARN`, a reboot is necessary. Else `PASS`. | RHEL family, Fedora |
| AppArmor | `aa-enabled` | `Yes`: `PASS`. Else `FAIL`. | Ubuntu |
| Unit | `apparmor` | Active: `PASS`. Else `FAIL`. Only with systemd. | Ubuntu |

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| `getenforce` | Install `policycoreutils` | Not installed. |
| `Permissive` | `setenforce 1`, a `.bak` copy of `/etc/selinux/config`, then `sed` sets `SELINUX=enforcing` | The mode is `Permissive`. Examine the refused actions first: `journalctl -b \| grep -i 'avc:.*denied'`. |
| `Disabled` | Install `selinux-policy-targeted`, `policycoreutils` and `grubby`. A `.bak` copy, `SELINUX=permissive`, `grubby` removes `selinux` and `enforcing`, `touch /.autorelabel`. The script logs `done, a reboot is necessary`. | The mode is `Disabled`. Make a snapshot first. |
| Mode at boot | A `.bak` copy, then `sed` sets `SELINUX=enforcing` | `FAIL`. |
| Kernel arguments | `grubby --update-kernel ALL --remove-args selinux` and `--remove-args enforcing`. The script logs `done, a reboot is necessary`. | `FAIL`. |
| AppArmor | Install `apparmor`, then `systemctl enable --now apparmor` | `FAIL`, no `apparmor=0` in `/proc/cmdline`, and systemd operates. |
| Unit `apparmor` | `systemctl enable --now apparmor` | `aa-enabled` gives `Yes`, the unit is not active, and systemd operates. |

Manual work:

- The reboot after the change from `Disabled` and after the change of the kernel arguments. Until the reboot, the report after the changes gives `WARN` for these items, not `FAIL`. Thus the necessary reboot does not change the exit code. After the relabel, the mode is `Permissive`. Run the script again to set `enforcing`.
- `apparmor=0` on the kernel command line. The `Fix:` line tells you to remove it from `GRUB_CMDLINE_LINUX` and `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub` and in the files in `/etc/default/grub.d/`. Then run `update-grub` and reboot.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS. In a container, the result is `INFO`.
- Not tested: `setenforce`, the change from `Disabled` and the relabel, `grubby`, AppArmor and the change of the unit `apparmor`. A container has no kernel of its own, and the step stops in a container.

[↑ Back to TOC](#table-of-contents)

## Step 10: Journal, swap, `/tmp` and `/dev/shm`

Chapter 01: [10. Journal, swap, /tmp and /dev/shm](../01-immediate-steps.md#10-journal-swap-tmp-and-devshm).

**Checks.**

| Item | Command or file | Result |
|------|-----------------|--------|
| Journal | `/etc/systemd/journald.conf.d/10-hardening.conf` has the line `Storage=persistent`, and `/var/log/journal` exists | Both: `PASS`. Else `FAIL`. |
| `rsyslog` | `rsyslog.service`: enabled or active | RHEL family and Fedora, with systemd, if the unit exists. Enabled or active: `FAIL`. Else `PASS`. Not examined on Ubuntu (the CIS profile wants `rsyslog`). |
| Swap | `swapon --show` | In a container: `INFO`. Swap: `PASS`. No swap and less than 4 GB (3906250 KiB) of memory: `FAIL`. No swap and 4 GB or more: `WARN`. |
| `/tmp` | `findmnt /tmp` and `/etc/fstab` | The mount is `tmpfs` with `nosuid`, `nodev` and `noexec`: `PASS`. The mount is a separate partition (not `tmpfs`) with the three options: `PASS`. CIS accepts this. Else, `/etc/fstab` has a correct line: `WARN`. A separate partition (a mount or a line in `/etc/fstab` that is not `tmpfs`) without the three options: `FAIL`, manual work. Else `FAIL`. |
| `/dev/shm` | `findmnt /dev/shm` and `/etc/fstab` | The same as `/tmp`. |

The step is the same on all OS, except `rsyslog`. On Ubuntu 26.04 and Fedora, `/tmp` is often a `tmpfs` mount of `tmp.mount`, without `noexec`.

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Journal | `mkdir -p /var/log/journal`. Write `10-hardening.conf`, mode `0644`: `[Journal]`, `Storage=persistent`, `SystemMaxUse=500M`, `Compress=yes`. Then `systemctl restart systemd-journald`. | `FAIL`. |
| `rsyslog` | `systemctl disable --now rsyslog.service`. The package stays. | `FAIL`. The script refuses if the journal is not persistent (the journal change comes first). The change fails if `rsyslog` is still active. |
| Swap | `install -m 0600` an empty `/swapfile`, `dd` 2048 MiB, `mkswap`, `restorecon /swapfile` (if SELinux operates), `swapon`. Add `/swapfile  none  swap  sw  0  0` to `/etc/fstab` (with a `.bak` copy), if the line is not there. If the last line of `/etc/fstab` has no newline, the script adds one first. | `FAIL` or `WARN`. The script refuses if `/swapfile` exists, if `/` is not `ext4` or `xfs`, or if `/` has 3 GiB of free space or less. |
| `/tmp`, `FAIL` | Write in `/etc/fstab`: `tmpfs  /tmp  tmpfs  rw,nosuid,nodev,noexec,relatime,mode=1777,size=<size>  0  0`. The size is `512M` with less than 2 GB (1953125 KiB) of memory, else `2G`. Then `systemctl daemon-reload`. If `/tmp` is a `tmpfs` mount now: `mount -o remount /tmp`. | `FAIL`. If `/tmp` is not a `tmpfs` mount, or the remount fails, the script logs `done, a reboot is necessary`. This is not a failed change, and the exit code does not change. |
| `/tmp`, `WARN` | `systemctl daemon-reload`, then `mount -o remount /tmp` | `WARN`, and `/tmp` is a `tmpfs` mount now. Else the `Fix:` line is `systemctl reboot`, and the script makes no change. If the remount fails, the script logs `done, a reboot is necessary`. This is not a failed change. |
| `/dev/shm`, `FAIL` | Write in `/etc/fstab`: `tmpfs  /dev/shm  tmpfs  rw,nosuid,nodev,noexec,relatime  0  0`. Then `systemctl daemon-reload` and `mount -o remount /dev/shm`. | `FAIL`. |
| `/dev/shm`, `WARN` | `mount -o remount /dev/shm` | `WARN`. |

For each change of `/etc/fstab`, the script keeps a `.bak` copy. It removes the lines for the mount point that are not comments and adds the new line. It sets the mode `0644` and runs `restorecon` if the command exists. If `findmnt --verify` finds an error, the script puts back the old file. The script does not remove a line that is not `tmpfs` (for example a separate disk partition). If `/etc/fstab` has such a line for the mount point, the change fails and the file does not change.

Manual work: the reboot for `/tmp`, swap on a file system that is not `ext4` or `xfs` (for example `btrfs` on Fedora Workstation), and a separate partition for `/tmp` or `/dev/shm` without `nosuid`, `nodev` and `noexec`. For the partition, add the three options to its line in `/etc/fstab`. Then run `findmnt --verify && systemctl daemon-reload && mount -o remount /tmp`.

**Tests.**

- `test-content.sh` runs the step in report mode on the eight OS. In a container, swap gives `INFO`, and `/dev/shm` is a `tmpfs` mount with the three options (`PASS`).
- AlmaLinux 9 and 10, Ubuntu 24.04 and 26.04, Fedora 44, `--apply`: the script wrote the journal file and the line for `/tmp` in `/etc/fstab`, with a `.bak` copy.
- Fedora 44: `mount -o remount /tmp` stopped with "permission denied" in the container.
- AlmaLinux 9 and Ubuntu 24.04, `--apply --only 10`: the script wrote the line for `/tmp` in `/etc/fstab`. The remount failed with "permission denied". The script logged `done, a reboot is necessary`, `0 failed`, and exit code 0. A second run (`WARN`) gave the same result.
- Rocky Linux 10.3 (VM), `rsyslog` active and enabled, persistent journal: `FAIL`. `--apply` stopped and disabled `rsyslog`; the package stayed. Then the CIS scan gave `pass` for `ensure_journald_and_rsyslog_not_active_together`, `rsyslog_files_*`, `rsyslog_filecreatemode` and `journald_storage`. Only `ensure_redhat_gpgkey_installed` failed (293 pass, 1 fail).
- Not tested: a real swap file, a remount of `/tmp` that operates, the remount of `/dev/shm`, a reboot with the new `/etc/fstab`.

[↑ Back to TOC](#table-of-contents)

## Step 11: Optional: fail2ban

Chapter 01: [11. Optional: fail2ban](../01-immediate-steps.md#11-optional-fail2ban).

The script does this step only with `--only`, for example `--only 11`.

**Checks.**

| Item | Command or file | Result | OS |
|------|-----------------|--------|----|
| Package | `fail2ban-client` | Installed: `PASS`. Else `FAIL`. | All |
| Jail | `/etc/fail2ban/jail.local` | Equal to the content below: `PASS`. A different file: `WARN`. No file: `FAIL`. | All |
| Firewall | `firewall-cmd --state` | Not active: `WARN`. fail2ban blocks addresses with rules in `firewalld`. Do step 6 first. | RHEL family, Fedora |
| Service | The unit `fail2ban` and `fail2ban-client status sshd` | Active with the jail `sshd`: `PASS`. Else `FAIL`. Without systemd: `INFO`. | All |

The content of `/etc/fail2ban/jail.local`:

```ini
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5

[sshd]
enabled = true
backend = systemd
```

If the SSH server uses a port that is not 22, the script adds `port = <ports>` under `[sshd]`. The ports are the ports of `sshd -T` and the port of `--ssh-port`, in numerical order, with commas between them (for example `port = 2222`). The report and the change use the same content. Thus a second run gives `PASS`.

**Fixes with --apply.**

| Item | Change | Conditions |
|------|--------|------------|
| Package (Fedora) | Install `fail2ban` | Not installed. |
| Package (AlmaLinux, Rocky Linux) | Install `epel-release`, then `fail2ban` | Not installed. |
| Package (RHEL) | `subscription-manager repos --enable codeready-builder-for-rhel-<major>-<arch>-rpms`, install `https://dl.fedoraproject.org/pub/epel/epel-release-latest-<major>.noarch.rpm`, then `fail2ban` | Not installed. RHEL has no package `epel-release` in its repositories. The script enables CodeReady Builder also if `epel-release` is installed. If `subscription-manager` cannot enable it (for example a cloud image with RHUI), the script installs `dnf-plugins-core` if necessary and uses `dnf config-manager --set-enabled`: first for the standard name if `dnf repolist --all` has it, else for each repository `codeready-builder*-rpms` that is not debug, source, beta, EUS, E4S, AUS or HTB. If no such repository exists, the change fails, but not if `epel-release` is installed: then the script logs this and continues. |
| Package (Ubuntu) | Install `fail2ban`, `nftables` and `python3-systemd` | Not installed. |
| Jail | Write `jail.local`, mode `0644`, with a `.bak` copy of the old file | `FAIL` or `WARN`. |
| Service | `fail2ban-client -t`, `systemctl enable fail2ban`, `systemctl restart fail2ban`. The unit must be active after 3 seconds. | `FAIL`. |

**Tests.**

- `test-content.sh` does not run step 11 (the test has no `--only`).
- `--only 11 --apply` on AlmaLinux 9 (EPEL and fail2ban) and Ubuntu 24.04 (`jail.local` with `port = 2222`): the script installed fail2ban, wrote `jail.local` and started the service. `fail2ban-client status sshd` operated.
- Fedora 44: fail2ban 1.1.0 from the Fedora repositories, with `firewallcmd-rich-rules`. `banip` and `unbanip` operated.
- Not tested: a ban after real failed logins on a server.

[↑ Back to TOC](#table-of-contents)

## Step 12: Backups

The script does not examine backups. It has no step 12. `--only 12` is a usage error (exit code `2`).

Do the manual work of [12. Backups](../01-immediate-steps.md#12-backups) in chapter 01. For the backups of the Podman stack, refer to [chapter 04, backups](../04-podman-stack.md#7-backups).

[↑ Back to TOC](#table-of-contents)

## How the tests run

Run the tests on a development computer with rootless Podman. Do not run them on a VPS.

```bash
./tests/test-content.sh [--keep] [<os> ...]
```

The names of the OS are `rocky10`, `rhel10`, `alma9`, `alma10`, `ubuntu2404`, `ubuntu2604`, `fedora44` and `fedora45`. Without a name, the script tests all eight. `rocky10` and `rhel10` are the main targets.

**The image.** `tests/Containerfile` builds one image for each OS:

- The base image is pinned: `quay.io/rockylinux/rockylinux:10.3`, `registry.access.redhat.com/ubi10/ubi:10.3` (UBI 10, no subscription), `almalinux:9.8`, `almalinux:10.2`, `ubuntu:24.04`, `ubuntu:26.04`, `fedora:44`, `fedora:45`.
- The image of the RHEL family and Fedora has `openssh-server`, `sudo`, `iproute`, `procps-ng`, `findutils` and `diffutils` (from `dnf`).
- The image of Ubuntu has `openssh-server`, `sudo`, `iproute2` and `procps` (`--no-install-recommends`). The build removes the package lists.
- `ssh-keygen -A` makes the host keys.
- `COPY . /guide` puts the repo in the image. There is no bind mount.

The image and the container have the label `io.unclejs.repo=guide_serverharden`. At the end, the script removes them (not with `--keep`).

**The test of immediate.sh.** `podman run` starts `tests/in-container.sh`, not systemd. In report mode, systemd does not operate. `tests/in-container.sh` does these actions:

1. It stops if it is not in a container or not `root`.
2. It records `/etc`: the mode, the owner and the SHA-256 of each file.
3. It runs `bash server/immediate.sh </dev/null`, without options, with a time limit of 3600 seconds.
4. The test is `PASS` if all these conditions are true:
   - The exit code is `0` or `1`.
   - The output has one line or more in the format `PASS|WARN|FAIL|INFO  step <n>: <text>`.
   - The output has no bash error (`line <n>:`, `unbound variable`, `syntax error`, `command not found`).
   - The time limit did not stop the script.
   - `server/immediate.sh` is executable.
   - `/etc` did not change.

Then the container does the tests of `scan.sh` and `remediate.sh`. They are not part of this page.

**The tests with --apply.** `test-content.sh` does not run `--apply`. The `--apply` results on this page come from manual tests in rootless containers that start systemd. The answers were `y`.

**The limits of a container.**

- The container has no kernel of its own. SELinux, AppArmor and swap give `INFO`.
- The container cannot set the clock. The time service does not start.
- `firewalld` and `ufw enable` do not operate.
- A remount of `/tmp` can fail with "permission denied". The script then logs `done, a reboot is necessary`.
- Step 0 gives `WARN`: the type is a container.

[↑ Back to TOC](#table-of-contents)

## Not tested

These items are not tested on any OS:

- Rocky Linux 9 and RHEL 9. Rocky Linux 10 and RHEL 10 are tested only in report mode (without `--apply`).
- A real VPS, a VM or bare metal.
- A reboot.
- SELinux: `setenforce`, the change from `Disabled` and the relabel, `grubby`, `semanage` for an SSH port.
- AppArmor, and the change of the unit `apparmor`.
- A real swap file.
- A remount of `/tmp` that operates.
- A firewall that operates, and a lockout test.
- A time service that synchronizes.
- A real SSH login with the key.
- `passwd` on a terminal.
- The remount of `/dev/shm`.
- The change of `postfix`, and a mail server that is not `postfix`.
- cloud-init on a real cloud server of Ubuntu.
- A real desktop session of Fedora Workstation.
- `--apply` on Fedora 45.

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
