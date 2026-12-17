# Chapter 01: Immediate steps

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

Do the steps of this chapter on the first day, before the server has an application or data.
A hosting provider makes its image for an easy first login, not for safety.

These are the typical gaps of a provider image:

- The user `root` can log in through SSH with a password. The provider sent that password by e-mail.
- A cloud-init file sets the password login of SSH to on again.
- No firewall operates. Often, there are no rules for IPv6.
- Security updates are not automatic.
- SELinux is disabled on some AlmaLinux images.
- The file `/root/.ssh/authorized_keys` contains keys that you do not know.
- Agents of the provider run on the server.
- Services that are not necessary are open, for example `rpcbind`, and Cockpit listens on all addresses.
- The server has no swap.
- The time zone is a local time zone, not UTC.
- The journal is not persistent.

Rules for this chapter:

- Run the commands on the server as `root`, unless the text says "on your computer".
- After step 4, `root` cannot log in through SSH. Then log in as the admin user and run `sudo -i`.
- "RHEL family" is AlmaLinux, Rocky Linux and RHEL, versions 9 and 10. "Ubuntu" is Ubuntu 24.04 LTS and 26.04 LTS.
- Fedora Linux 44 and higher uses the commands of the RHEL family, with some differences. Refer to [Fedora Linux](#fedora-linux).
- Replace the values in `<...>` with your own values. `<admin>` and `<name>` are the name of the admin user. `<server>` is the address of the server.
- The step numbers are the same as the numbers in the report of `server/immediate.sh`.

## Table of Contents

- [Quick path](#quick-path)
- [0. Before you start](#0-before-you-start)
- [1. Update all packages](#1-update-all-packages)
  - [Key access before all changes](#key-access-before-all-changes)
  - [Updates](#updates)
- [2. Root password, time and host name](#2-root-password-time-and-host-name)
- [3. Admin user with an SSH key](#3-admin-user-with-an-ssh-key)
  - [Add a key to a hardened server](#add-a-key-to-a-hardened-server)
- [4. SSH daemon](#4-ssh-daemon)
  - [Optional: a different SSH port](#optional-a-different-ssh-port)
- [5. Unknown keys, users and agents](#5-unknown-keys-users-and-agents)
- [6. Firewall](#6-firewall)
  - [Only SSH and the listed ports](#only-ssh-and-the-listed-ports)
- [7. Services that are not necessary](#7-services-that-are-not-necessary)
  - [Cockpit on the loopback address](#cockpit-on-the-loopback-address)
  - [Other services](#other-services)
- [8. Automatic security updates](#8-automatic-security-updates)
- [9. SELinux or AppArmor](#9-selinux-or-apparmor)
- [10. Journal, swap, `/tmp` and `/dev/shm`](#10-journal-swap-tmp-and-devshm)
  - [Journal](#journal)
  - [Swap](#swap)
  - [Mounts for `/tmp` and `/dev/shm`](#mounts-for-tmp-and-devshm)
- [11. Optional: fail2ban](#11-optional-fail2ban)
- [12. Backups](#12-backups)
- [Fedora Linux](#fedora-linux)
  - [Fedora Workstation](#fedora-workstation)
- [Result](#result)
- [Next](#next)

## Quick path

The script `server/immediate.sh` examines steps 0 to 10 of this chapter and can do most of them. It examines step 11 only with `--only 11`.
The script cannot do these items:

- the work at the provider (step 0),
- the host name (step 2: the script examines it and can add the line for `/etc/hosts`),
- the work on your computer (the SSH key of step 3),
- the unknown keys, users and agents (step 5: the script shows them, you remove them),
- the removal of the kernel option `apparmor=0` on Ubuntu (step 9: the script shows the procedure),
- a reboot (the script tells you when a reboot is necessary),
- the backups (step 12).

The script sets a password with `passwd` only if you start it from a terminal.

1. Do [step 0](#0-before-you-start).
2. Go to the folder `guide_serverHarden` on the server.
3. Show the report:

   ```bash
   sudo ./server/immediate.sh --admin-user <name>
   ```

   Result: for each step, the script prints one line or more, in the format `PASS|WARN|FAIL|INFO  step <n>: <text>`. A line `Fix: <text>` follows the `WARN` items and the `FAIL` items, and some `INFO` items. It gives the command or the manual work that corrects them. In step 4, one `Fix` line follows all `FAIL` lines of the `sshd` values. The last line gives the number of results of each type. The script changes nothing in this mode.
   If you are `root`, `sudo` is not necessary.

4. Read the section of each step that is not `PASS`.

   **WARNING:** Keep one `root` session open during the subsequent step. Do not close it until a new login as the admin user operates. Step 4 stops the `root` login and the password login of SSH.

5. Apply the steps:

   ```bash
   sudo ./server/immediate.sh --apply --admin-user <name>
   ```

   The script examines each step, and then it does the changes for the items that are not `PASS`. It asks for a confirmation (`y`) before each change. Without the answer `y`, it does not do the change. After all steps, it shows the report again.

   - Before the script replaces or extends a file, it keeps a copy: `<file>.<yyyy-MM-dd_HH-mm-ss>.bak`.
   - Step 4 does not change the SSH server if you do not give `--admin-user`, or if the admin user does not exist, has no SSH key that `sshd` can use (see step 3), is not in the group `wheel` or `sudo`, or has no password. If `sshd -t` finds an error in the new file, the script puts back the old file.
   - Step 4 also does not change the SSH server if `/etc/ssh/sshd_config` has no line `Include /etc/ssh/sshd_config.d/*.conf`. Without this line, the file `01-hardening.conf` has no effect. The script does not add the line: the line also activates the other files in `/etc/ssh/sshd_config.d/`. Examine these files, then add the line yourself.
   - The script never reboots the server. If a change is done but only a reboot applies it, the script shows `done, a reboot is necessary`. At the end, it shows the number of these changes.

6. If the report tells you to reboot, reboot the server:

   ```bash
   systemctl reboot
   ```

7. Show the report again. Do this until no line shows `FAIL`.

   Result: the exit code is `0`.

The options:

| Option | Function |
|--------|----------|
| `--apply` | Does the changes, with a confirmation before each change. Without this option, the script changes nothing. |
| `--admin-user <name>` | The name of the admin user. Steps 3 and 4 use it. Without this option, step 4 does not change the SSH server. |
| `--ssh-port <port>` | Use this option if SSH must use a port that is not `22`. Steps 4, 6 and 11 use it. Refer to [Optional: a different SSH port](#optional-a-different-ssh-port). |
| `--only <n,n,...>` | The script does only the steps with these numbers (`0` to `11`). Example: `--only 4,6`. |
| `-h`, `--help` | Shows the help. |

Step 11 (fail2ban) is optional. The script examines it only with `--only 11`. Without `--only`, the report has one `INFO` line for step 11.

The exit code is `0` if no item has the result `FAIL`. It is `1` if one item or more has the result `FAIL`. It is `2` if the usage is not correct. With `--apply`, the exit code comes from the report after the changes. It is also `1` if one change or more failed (`Changes: <n> done, <n> failed, ...` with more than `0` failed). A reboot that is necessary does not change the exit code.

The subsequent sections give each step in detail, for manual work.
For the checks, the fixes and the tests of each step of the script, see [the reference of immediate.sh](docs/immediate-reference.md).

[↑ Back to TOC](#table-of-contents)

## 0. Before you start

A hardening step can stop SSH. Then the snapshot and the console of the provider are the only ways back.

All operating systems:

1. Make a snapshot of the server in the web page of the provider.
2. Open the console of the provider (VNC, serial or rescue).
3. Log in as `root` in the console.

   Result: you have a shell on the server without SSH. If you do not know the password of `root`, do step 2 first. Then do this test again.

4. Open one SSH session as `root`. Keep it open until step 4 is complete.
5. Examine the type of the VPS:

   ```bash
   systemd-detect-virt
   ```

   Result: a full virtual machine, for example `kvm`, `qemu`, `vmware`, `microsoft` or `xen`.
   The result must not be `openvz` or `lxc`. A VPS of the container type uses the kernel of the provider. SELinux, auditd and rootless Podman do not operate there. Use a KVM VPS.

6. Record the addresses of the server and the SSH port:

   ```bash
   ip -brief address
   sshd -T | grep -iE '^port '
   ```

7. Examine the cloud firewall (security group) in the web page of the provider. Record its state and its open ports.

Make sure:

- You have the name and the time of the snapshot.
- You can log in through the console.
- You have a record of the IPv4 address, the IPv6 address, the SSH port and the state of the cloud firewall.

[↑ Back to TOC](#table-of-contents)

## 1. Update all packages

### Key access before all changes

Before you change the server, make sure that you cannot lock yourself out. Step 4 stops the `root` login and the password login through SSH. After step 4, only an SSH key opens the server. Without a key, only the console of the provider is left.

Make sure that:

- the admin user has your SSH key in `~/.ssh/authorized_keys`, and you can log in with it (see [step 3](#3-admin-user-with-an-ssh-key));
- the admin user has a second key, the backup: a key of a second computer, or a key that you keep offline. If you lose the first key, the second key opens the server;
- you know how to log in through the console of the provider.

On the server, count the keys of the admin user:

```bash
grep -cE '^[[:space:]]*[^#[:space:]]' /home/<admin>/.ssh/authorized_keys
```

Result: `2` or more.

Step 1 of the script `server/immediate.sh` does this check first, if you give `--admin-user <name>`:

| Result | Meaning |
|--------|---------|
| `PASS` | The admin user has two keys or more, and `sshd` can use them. |
| `WARN` | The admin user has only one key. Add a second key. Or: no `--admin-user` is given. |
| `FAIL` | The user does not exist, has no key, or `sshd` refuses the key (owner or mode of the home directory, `~/.ssh` or `authorized_keys`). Do [step 3](#3-admin-user-with-an-ssh-key) before step 4. |

The script cannot add a key: only you have the public key. Step 4 of the script does not change SSH if the admin user has no key that `sshd` can use.

[↑ Back to TOC](#table-of-contents)

### Updates

A provider image can be many months old. It does not have the security updates that came after the image was made.

RHEL family:

```bash
dnf -y upgrade
dnf -y install dnf-utils
needs-restarting -r
```

The package name `dnf-utils` installs the package `yum-utils`. It contains the command `needs-restarting`.
If `needs-restarting -r` shows `Reboot is required`, run `systemctl reboot`. This is the case after an update of the kernel.
On Fedora, the command is `dnf needs-restarting -r`. Refer to [Fedora Linux](#fedora-linux).

Ubuntu:

```bash
apt-get update
apt-get -y full-upgrade
ls /var/run/reboot-required
```

If the file `/var/run/reboot-required` exists, run `systemctl reboot`.

Make sure (RHEL family):

```bash
dnf check-update
needs-restarting -r
```

Result: `dnf check-update` shows no packages and its exit code is `0`. The exit code `100` means that updates are available.
`needs-restarting -r` shows `Reboot should not be necessary.` and its exit code is `0`.

Make sure (Ubuntu):

```bash
apt-get -s full-upgrade | grep -c '^Inst '
ls /var/run/reboot-required
```

Result: `0` and `No such file or directory`.
The script `server/immediate.sh` does the same count: it counts the lines `Inst` of `apt-get -s full-upgrade`. In report mode, the script does not run `apt-get update`. Thus the count applies to the package lists of the last `apt-get update`. The report shows the date of these lists.
The package `unattended-upgrades` of [step 8](#8-automatic-security-updates) writes the file `/var/run/reboot-required` after an update of the kernel.

[↑ Back to TOC](#table-of-contents)

## 2. Root password, time and host name

The provider knows the first password of `root`. The console of the provider must have a password for `root` that only you know.
Logs must use UTC, and the clock must be correct. If not, you cannot compare the logs of two servers.

All operating systems:

1. Set a new password for `root`. Use a long random password and keep it in a password manager:

   ```bash
   passwd root
   ```

2. Set the time zone to UTC:

   ```bash
   timedatectl set-timezone UTC
   ```

3. Set the host name:

   ```bash
   hostnamectl set-hostname <host-name>
   ```

4. Make sure that the server can resolve its host name:

   ```bash
   getent hosts "$(hostname)"
   ```

   Result: one line with an address. If the command prints nothing, add this line to `/etc/hosts`:

   ```text
   127.0.1.1  <host-name>
   ```

Then set the time service.

RHEL family (chrony):

```bash
dnf -y install chrony
systemctl enable --now chronyd
chronyc tracking
```

Ubuntu 24.04 (the default time service is `systemd-timesyncd`):

```bash
timedatectl set-ntp true
timedatectl timesync-status
```

Ubuntu 26.04 (the default time service is chrony, and the name of the unit is `chrony`):

```bash
apt-get -y install chrony
systemctl enable --now chrony
chronyc tracking
```

A provider image can have a different time service than the default. Use only one time service on a server.

Make sure (all operating systems):

```bash
timedatectl show -p Timezone -p NTPSynchronized
hostnamectl hostname
```

Result:

```text
Timezone=UTC
NTPSynchronized=yes
<host-name>
```

`NTPSynchronized=yes` can come some minutes after the start of the time service.
After this step, log in through the console of the provider with the new password of `root`.

[↑ Back to TOC](#table-of-contents)

## 3. Admin user with an SSH key

The daily work must not use `root`. An admin user with `sudo` gives a record of each person, and an SSH key is much stronger than a password.
The admin user must have a password, because `sudo` asks for it. The CIS profile of chapter 02 removes `NOPASSWD` from the `sudo` rules.

On the server, RHEL family (the group for `sudo` is `wheel`):

```bash
useradd -m -s /bin/bash -G wheel <admin>
passwd <admin>
```

On the server, Ubuntu (the group for `sudo` is `sudo`):

```bash
useradd -m -s /bin/bash -G sudo <admin>
passwd <admin>
```

If the command `sudo` is not installed, install the package `sudo` with `dnf -y install sudo` or `apt-get -y install sudo`.

On your computer:

1. Make an ed25519 key. Give the key a passphrase:

   ```bash
   ssh-keygen -t ed25519 -a 100 -C "<admin>@<your-computer>"
   ```

   If you have an ed25519 key already, you can use that key.

2. Copy the public key to the server:

   ```bash
   ssh-copy-id -i ~/.ssh/id_ed25519.pub <admin>@<server>
   ```

   `ssh-copy-id` uses the password of the admin user. If the image already refuses the password login, the command fails. Then run these commands on the server as `root`. Put the one line of the file `~/.ssh/id_ed25519.pub` in the place of `<public-key-line>`:

   ```bash
   install -d -m 0700 -o <admin> -g <admin> /home/<admin>/.ssh
   printf '%s\n' '<public-key-line>' >> /home/<admin>/.ssh/authorized_keys
   chown <admin>:<admin> /home/<admin>/.ssh/authorized_keys
   chmod 0600 /home/<admin>/.ssh/authorized_keys
   ```

   On the RHEL family, also run `restorecon -R /home/<admin>/.ssh`.

`sshd` refuses the key if other users can write to the home directory, to `~/.ssh` or to `authorized_keys` (the setting `StrictModes`). The owner of `~/.ssh` and `authorized_keys` must be the admin user. To remove the write permission of the group and other users from the home directory, run `chmod go-w /home/<admin>`.
The script `server/immediate.sh` examines these modes. Step 4 of the script does not change the SSH server if a mode or an owner is not correct, or if `~/.ssh` does not have the mode `0700`.

**WARNING:** Do the subsequent test before you start step 4. Step 4 stops the `root` login. If the admin user cannot log in or cannot use `sudo`, you have no access to the server.

Make sure, on your computer, in a second terminal:

```bash
ssh -o PasswordAuthentication=no <admin>@<server>
```

Result: you are logged in as the admin user. SSH can ask for the passphrase of the key. It must not ask for the password of the admin user. Then, in that session:

```bash
id
sudo -v
```

Result: `id` shows the group `wheel` (RHEL family) or `sudo` (Ubuntu). `sudo -v` asks for the password of the admin user and then prints nothing.

Add the second key (the backup) now, in the same way. See [Key access before all changes](#key-access-before-all-changes).

[↑ Back to TOC](#table-of-contents)

### Add a key to a hardened server

After step 4, the server refuses the password login through SSH. Thus `ssh-copy-id` with a password does not operate. To add a key, for example of a new computer, use one of these ways.

**With a key that operates.** On a computer that can log in, send the new public key to the server:

```bash
ssh <admin>@<server> 'cat >> ~/.ssh/authorized_keys' < new-key.pub
```

Here `new-key.pub` is the public key file of the new computer. Copy it to this computer first. It is not secret.

**Without a key that operates: the console of the provider.** The console does not use SSH. There, the password login operates. Log in as the admin user and add the one line of the public key:

```bash
printf '%s\n' '<public-key-line>' >> ~/.ssh/authorized_keys
chmod 0600 ~/.ssh/authorized_keys
```

On the RHEL family, also run `restorecon -R ~/.ssh`.

Then, on the new computer, make sure that the key operates:

```bash
ssh -o PasswordAuthentication=no -i ~/.ssh/<new-key> <admin>@<server>
```

`-i` is necessary only if the key file does not have a standard name, for example `~/.ssh/id_ed25519`. For a key with a different name, you can add these lines to `~/.ssh/config` on your computer:

```text
Host <server>
    User <admin>
    IdentityFile ~/.ssh/<new-key>
```

To remove a key, for example of a lost computer, remove its line from `~/.ssh/authorized_keys` on the server. Do this in a session that uses a different key.

[↑ Back to TOC](#table-of-contents)

## 4. SSH daemon

Programs on the internet try passwords on each SSH server, all the time. With the settings of this step, `root` cannot log in through SSH and a password is not sufficient for a login.

**WARNING:** Do not close the open `root` session until a new login as the admin user operates. If the settings are not correct, the open session is the only access through SSH.

The file name of the settings is important. For each setting, `sshd` uses the first value that it reads.
The file `/etc/ssh/sshd_config` reads the files in `/etc/ssh/sshd_config.d/` in the sequence of their names, before its own settings.
Many provider images have the file `/etc/ssh/sshd_config.d/50-cloud-init.conf` with `PasswordAuthentication yes`.
On Rocky Linux 10 and RHEL 10, the package `openssh-server` puts only `40-redhat-crypto-policies.conf` and `50-redhat.conf` in the directory. On AlmaLinux 9 and 10, the directory can also have the file `25-permitrootlogin.conf` with `PermitRootLogin yes`. On all of the RHEL family, an installer can write the same line in `01-permitrootlogin.conf`.
Thus the file name of this step must sort before these names. The name `01-hardening.conf` sorts before `01-permitrootlogin.conf`, `25-` and `50-`.
After the remediation of [chapter 02](02-openscap-cis-l1.md#5-make-the-fix-script-and-read-it), the directory also has the files `00-complianceascode-hardening.conf` and `01-complianceascode-reinforce-os-defaults.conf`. These names sort before `01-hardening.conf`. This is not a problem: the remediation writes `PermitRootLogin no` and no line `AllowUsers`. Thus the values of this step stay in effect.

A different file that sorts before `01-hardening.conf` wins over it. Example: a test VM had `00-allow-pass.conf` with `PasswordAuthentication yes` and `PermitRootLogin yes`. Then the values of this step have no effect. Look for such files:

```bash
grep -iE '^[[:space:]]*(PermitRootLogin|PasswordAuthentication|KbdInteractiveAuthentication|MaxAuthTries)' /etc/ssh/sshd_config.d/0*.conf
```

Put `#` before the weak lines. Keep the other lines of the file, for example `Port`. The script `server/immediate.sh` shows `FAIL` for such a file. With `--apply`, it puts `#` before the weak lines and keeps a copy `<file>.<stamp>.bak`, unless a package owns the file.
The remediation removes the lines `PermitRootLogin` and `MaxAuthTries` from `01-hardening.conf` and writes the same values in `00-complianceascode-hardening.conf`. Do not delete that file. See [Undo an SSH drop-in file](03-workable-server.md#undo-an-ssh-drop-in-file).

The script `server/immediate.sh` writes the same file `01-hardening.conf` with the mode `0600`. If the file already has a line `AllowUsers`, the script keeps these names and adds the admin user. If the file already has a line `Port` and you do not give `--ssh-port`, the script keeps that port. The script runs `sshd -t` before it loads the configuration. If `sshd -t` finds an error, the script puts back the old file. If the script cannot put back the old file, it shows `ERROR` and the command that puts it back. Do not close the SSH session. Run that command. On Ubuntu, after a change of the port, the script also runs `systemctl daemon-reload` and `systemctl restart ssh.socket`, but only if the unit `ssh.socket` is enabled.

All operating systems:

1. Make sure that `/etc/ssh/sshd_config` reads the directory:

   ```bash
   grep -n '^Include' /etc/ssh/sshd_config
   ls -l /etc/ssh/sshd_config.d/
   ```

   Result: the line `Include /etc/ssh/sshd_config.d/*.conf`, and the list of the files in the directory.

   If the line `Include` is not there, the file of the subsequent step has no effect. Examine the files in the directory first: the line also activates them. Then add the line at the top of `/etc/ssh/sshd_config`. The script `server/immediate.sh` shows `FAIL` and does not write `01-hardening.conf` without this line.

2. Write the file. Replace `<admin>` with the name of the admin user:

   ```bash
   cat > /etc/ssh/sshd_config.d/01-hardening.conf <<'EOF'
   PermitRootLogin no
   PasswordAuthentication no
   KbdInteractiveAuthentication no
   MaxAuthTries 4
   AllowUsers <admin>
   EOF
   chmod 0600 /etc/ssh/sshd_config.d/01-hardening.conf
   ```

   Only the users in the line `AllowUsers` can log in through SSH. If a different user must log in through SSH, add its name to the line, with a space between the names.

3. If the directory `/etc/cloud/cloud.cfg.d` exists, write the file for cloud-init. Without this file, cloud-init can set the password login to on again when the provider makes the server again:

   ```bash
   cat > /etc/cloud/cloud.cfg.d/99-hardening.cfg <<'EOF'
   ssh_pwauth: false
   disable_root: true
   EOF
   ```

4. Test the configuration:

   ```bash
   sshd -t
   ```

   Result: no output and the exit code `0`. If the command shows an error, correct the file. Do not continue with an error.

   On Ubuntu 24.04, the command can show `Missing privilege separation directory: /run/sshd`. This occurs if no SSH session was open after the last boot, for example when you work in the console. Then run `mkdir -p /run/sshd` and do the test again.

5. Load the configuration.

   RHEL family:

   ```bash
   systemctl reload sshd
   ```

   Ubuntu (the name of the unit is `ssh`):

   ```bash
   systemctl reload ssh
   ```

   Ubuntu 24.04 and later start `ssh.service` at the first connection (unit `ssh.socket`). If the reload shows that the unit is not active, this is not an error. The subsequent connection uses the new configuration.

Make sure, on the server:

```bash
sshd -T | grep -iE '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|maxauthtries|allowusers)'
```

Result:

```text
maxauthtries 4
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
allowusers <admin>
```

OpenSSH 10.5 and higher (for example on Fedora 45) shows the keys in mixed case, for example `PermitRootLogin no`. Thus the command uses `grep -i`.

Make sure, on your computer, in a new terminal:

```bash
ssh <admin>@<server>
ssh root@<server>
ssh -o PubkeyAuthentication=no <admin>@<server>
```

Result: the first command logs in. The second command and the third command stop with `Permission denied`.
Only now, close the `root` session.

[↑ Back to TOC](#table-of-contents)

### Optional: a different SSH port

A different port decreases the noise in the logs only. It is not a protection: a port scan finds the port in a short time.
If you use a different port, use a port below `1024`. Only `root` can open such a port.

**WARNING:** Keep one session open during this procedure. Do not remove the rule for port `22` from the firewall until a login on the new port operates.

With `--apply --ssh-port <port>`, the script does steps 1 to 4 of this procedure on the server. Step 4 of the script gives the port the SELinux type, opens the port in the firewall if the firewall is active, and then writes the line `Port`. Step 4 of the script does these changes only if an item of step 4 has the result `FAIL` and no condition stops the change of the SSH server. Refer to the conditions in the [Quick path](#quick-path). If the firewall is not active, step 6 of the script opens the port before it starts the firewall. The script keeps the rule for port `22`. It cannot open the port in the cloud firewall of the provider. Thus open the port in the cloud firewall before you start the script. Then do steps 5 and 6 of this procedure yourself.
If the port is not below `1024`, the script shows `WARN`.

The script does not write the new port if the port does not have the SELinux type (SELinux on), or if the firewall is active and does not permit the port. If you do not accept the change of the SELinux type or of the firewall, or if that change fails, the SSH server does not change.

The script also keeps the port `22` in `01-hardening.conf`: it writes `Port 22` and `Port <port>`. Thus your session on port `22` stays possible if the new port does not operate. The script keeps the old port only if the file has no line `Port` and no other file of `sshd` has a line `Port`. If the file has other `Port` lines, the script keeps them. Step 4 of the report shows `INFO` while `sshd` also uses the old port. After step 5 of this procedure, remove the line `Port 22` from `01-hardening.conf`, then run `sshd -t` and load the configuration (step 4 of this procedure). Then do step 6. The script does not remove the old port.

1. Open the new port in the firewall of the server and in the cloud firewall of the provider. If the firewall of the server is not active, do [step 6](#6-firewall) first.

   RHEL family:

   ```bash
   firewall-cmd --permanent --add-port=<port>/tcp
   firewall-cmd --reload
   ```

   Ubuntu:

   ```bash
   ufw allow <port>/tcp
   ```

2. On the RHEL family, give the port the SELinux type of SSH. The command `semanage` is in the package `policycoreutils-python-utils`:

   ```bash
   dnf -y install policycoreutils-python-utils
   semanage port -a -t ssh_port_t -p tcp <port>
   ```

3. Add the port to the file of step 4:

   ```bash
   printf 'Port <port>\n' >> /etc/ssh/sshd_config.d/01-hardening.conf
   sshd -t
   ```

4. Load the configuration.

   RHEL family:

   ```bash
   systemctl reload sshd
   ```

   Ubuntu 24.04 and later (systemd opens the port with the unit `ssh.socket`):

   ```bash
   systemctl daemon-reload
   systemctl restart ssh.socket
   ```

5. On your computer, log in on the new port in a new terminal:

   ```bash
   ssh -p <port> <admin>@<server>
   ```

6. After the login operates, remove the rule for port `22`.

   RHEL family:

   ```bash
   firewall-cmd --permanent --remove-service=ssh
   firewall-cmd --reload
   ```

   Ubuntu:

   ```bash
   ufw delete allow OpenSSH
   ```

Make sure:

```bash
sshd -T | grep -iE '^port '
ss -tlpn | grep -E ':(22|<port>) '
```

Result: `port <port>`, and a line for the new port only.

[↑ Back to TOC](#table-of-contents)

## 5. Unknown keys, users and agents

A provider image can contain SSH keys, users, `sudo` rules and agents that you did not make. Each of them is a possible way into the server.

All operating systems:

1. Examine the SSH keys of `root` and of all users:

   ```bash
   cat /root/.ssh/authorized_keys
   ls -l /home/*/.ssh/authorized_keys
   ```

   Remove each line with a key that you do not know.

2. Examine the users that can log in:

   ```bash
   awk -F: '$3>=1000 || $3==0' /etc/passwd
   ```

   Result: `root`, `nobody` and the admin user. Only `root` can have the user ID `0`.
   An image can also have a default user, for example `almalinux`, `cloud-user`, `ec2-user` or `ubuntu`. If you do not use that user, remove it with `userdel -r <user>`.

3. Examine the `sudo` rules without a password:

   ```bash
   grep -r NOPASSWD /etc/sudoers /etc/sudoers.d
   ```

   **CAUTION:** Before you remove a `NOPASSWD` rule of a user, make sure that the user has a password. Without a password, that user cannot use `sudo`.

   Remove each rule with `NOPASSWD`. cloud-init writes such a rule for the default user in the file `/etc/sudoers.d/90-cloud-init-users`.

4. Examine the services that run:

   ```bash
   systemctl list-units --type=service --state=running
   ```

   The service `qemu-guest-agent` is normal on a KVM VPS. The provider uses it for snapshots and for a clean stop.
   Remove the agents for monitoring or backup that you do not use.

5. To remove an agent, find its package and remove the package.

   RHEL family:

   ```bash
   rpm -qf /usr/lib/systemd/system/<unit>.service
   dnf -y remove <package>
   ```

   Ubuntu:

   ```bash
   dpkg -S <unit>.service
   apt-get -y purge <package>
   ```

Make sure:

```bash
grep -r NOPASSWD /etc/sudoers /etc/sudoers.d
awk -F: '$3==0 {print $1}' /etc/passwd
```

Result: the first command prints nothing. The second command prints `root` only.

[↑ Back to TOC](#table-of-contents)

## 6. Firewall

Without a firewall, each service that listens on the server is open to the internet. The firewall must refuse all incoming connections, except the ports that you open.
The cloud firewall (security group) of the provider is a second layer. It does not replace the firewall of the server.

**WARNING:** Add the rule for SSH before you start the firewall. Without that rule, the firewall stops your SSH session. If SSH uses a different port, add that port.

The script `server/immediate.sh` adds the SSH rules before the other changes of the firewall. It finds the SSH ports with `sshd -T`. It does not start the firewall or change the default zone if `sshd -T` stops with an error, or if a rule for an SSH port is missing. On Ubuntu, it also does not set `deny incoming` on an active `ufw` for these reasons.

RHEL family (firewalld):

```bash
dnf -y install firewalld
systemctl enable --now firewalld
firewall-cmd --permanent --add-service=ssh
firewall-cmd --permanent --remove-service=cockpit
firewall-cmd --permanent --remove-service=dhcpv6-client
firewall-cmd --reload
firewall-cmd --list-all
```

- The default zone `public` of firewalld permits `ssh`, `cockpit` and `dhcpv6-client`. Thus the session on port `22` stays open when firewalld starts.
- If SSH uses a different port, run `firewall-offline-cmd --add-port=<port>/tcp` before `systemctl enable --now firewalld`.
- If the zone does not have a service, `--remove-service` shows `NOT_ENABLED`. This is not an error.
- If `firewall-cmd --list-all` shows more services or ports, remove them with `--remove-service=<name>` or `--remove-port=<port>/<proto>`. Keep only `ssh` and the ports of `tailoring/firewall.allow`.
- Fedora has different default zones. Refer to [Fedora Linux](#fedora-linux).

Ubuntu (ufw):

```bash
apt-get -y install ufw
ufw allow OpenSSH
ufw default deny incoming
ufw default allow outgoing
ufw enable
```

- `ufw allow OpenSSH` opens port `22`. If SSH uses a different port, run `ufw allow <port>/tcp`.
- `ufw enable` asks for a confirmation. Answer `y`.
- `ufw show added` shows the rules. Remove each `allow` rule that is not for SSH or for a port of `tailoring/firewall.allow`: `ufw delete allow <port>/<proto>`.

[↑ Back to TOC](#table-of-contents)

### Only SSH and the listed ports

The standard is the same on each server: the firewall permits SSH and nothing more. The file `tailoring/firewall.allow` lists the other ports that must stay open, one on each line (`<port>/tcp` or `<port>/udp`). It is empty by default. Write the reason as a comment on the same line:

```text
8443/tcp   # HTTPS of the stack (chapter 04)
```

The script `server/immediate.sh` finds the SSH ports with `sshd -T`. They are not necessary in the file. With `--apply`, step 6 does this:

- It adds the ports of the file that the firewall does not permit.
- firewalld: it removes from the default zone each service (for example `cockpit`, `dhcpv6-client`, `mdns`), port, protocol and source port that is not SSH and not in the file.
- ufw: it removes each `allow` and `limit` rule that is not SSH and not in the file. It keeps the `deny` rules.
- It does not change forward ports, rich rules or policies of firewalld. [Chapter 04](04-podman-stack.md) uses them for the redirects of the ports `80` and `443`. The script shows them as an `INFO` line.
- ufw: it does not remove a rule with a port list (`80,22`), a port range (`20:30`) or special characters. It shows such a rule as `FAIL`. Examine and remove it by hand.
- It changes nothing if the rules do not permit SSH now, if `sshd -T` stops with an error, or if a line of the file is not valid. On firewalld, it reloads only if the permanent rules still permit SSH after the change.
- It examines and changes only the default zone of firewalld. If an interface or a source address uses a different zone (`firewall-cmd --get-active-zones`), examine that zone by hand.

Thus a port that you open by hand and do not add to the file closes at the next run of the script. Add the port to the file first.

The removal of `dhcpv6-client` stops DHCPv6 (port `546/udp`). An IPv6 address from SLAAC (router advertisements) or a static IPv6 address does not use DHCPv6. Most VPS providers use one of these. If the server gets its IPv6 address with DHCPv6, add `546/udp` to the file.

firewalld and ufw make rules for IPv4 and for IPv6. For ufw, the file `/etc/default/ufw` must contain `IPV6=yes`. This is the default.

Make sure, on the server (RHEL family):

```bash
firewall-cmd --state
firewall-cmd --list-all
ss -tulpn
```

Result: `running`. The line `services:` shows `ssh` only. The line `ports:` shows only the ports of `tailoring/firewall.allow`.

Make sure, on the server (Ubuntu):

```bash
ufw status verbose
grep '^IPV6' /etc/default/ufw
ss -tulpn
```

Result: `Status: active`, `Default: deny (incoming), allow (outgoing)`, one rule for SSH for IPv4 and one for IPv6 (`(v6)`), and `IPV6=yes`.

`ss -tulpn` shows each service that listens. Make sure that you know each line.

Make sure, from a different computer, for IPv4 and for IPv6:

```bash
nmap -Pn -4 <server-ipv4>
nmap -Pn -6 <server-ipv6>
```

Result: only the SSH port and the ports of `tailoring/firewall.allow` are `open`. Port `9090` (Cockpit) is not open. Without `nmap`, you can test one port with `nc -vz -w 3 <server> <port>`.

[↑ Back to TOC](#table-of-contents)

## 7. Services that are not necessary

Each service that listens on the network is a possible way into the server. Only the services of the function of the server are necessary.

[↑ Back to TOC](#table-of-contents)

### Cockpit on the loopback address

Cockpit is the web console for the administration of the server. The standard is the same on each server: Cockpit is installed and runs, but it listens only on `127.0.0.1:9090`. The firewall does not open port `9090`. You use Cockpit through an SSH tunnel, thus the login to Cockpit needs the SSH key first.

1. Install Cockpit.

   RHEL family:

   ```bash
   dnf -y --setopt=install_weak_deps=False install cockpit
   ```

   Without the weak dependencies, `dnf` does not install PackageKit (see [step 8](#8-automatic-security-updates)).

   Ubuntu:

   ```bash
   apt-get -y install --no-install-recommends cockpit
   ```

2. Let `cockpit.socket` listen only on the loopback address. The empty line `ListenStream=` removes the default (port `9090` on all addresses):

   ```bash
   mkdir -p /etc/systemd/system/cockpit.socket.d
   printf '[Socket]\nListenStream=\nListenStream=127.0.0.1:9090\n' \
     > /etc/systemd/system/cockpit.socket.d/10-hardening.conf
   systemctl daemon-reload
   systemctl enable cockpit.socket
   systemctl restart cockpit.socket
   ```

3. On your computer, open the tunnel, then open `https://localhost:9090` in the browser:

   ```bash
   ssh -L 9090:127.0.0.1:9090 <admin>@<server>
   ```

   Log in to Cockpit with the admin user and its password. The browser shows a warning for the self-signed certificate of Cockpit.

Make sure, on the server:

```bash
systemctl is-enabled cockpit.socket
systemctl is-active cockpit.socket
ss -tlnp | grep 9090
```

Result: `enabled`, `active`, and one line with `127.0.0.1:9090`. A line with `*:9090`, `0.0.0.0:9090` or `[::]:9090` is an error.

The script `server/immediate.sh` examines these items. With `--apply`, it installs Cockpit if necessary, writes the drop-in, and enables and starts `cockpit.socket`.

[↑ Back to TOC](#table-of-contents)

### Other services

All operating systems:

1. Find the units that exist on the server:

   ```bash
   systemctl list-unit-files 'rpcbind*' 'avahi*' 'cups*'
   ```

2. Stop and disable the units that exist. Run only the lines for the units that the list of step 1 shows:

   ```bash
   systemctl disable --now rpcbind.socket rpcbind.service
   systemctl disable --now avahi-daemon.socket avahi-daemon.service
   systemctl disable --now cups.socket cups.path cups.service
   ```

   Do not disable `rpcbind` if the server uses NFS version 3.

3. Find a mail server (MTA) that listens on a public address:

   ```bash
   ss -tlpn | grep ':25 '
   ```

   Result: no line, or lines with `127.0.0.1:25` and `[::1]:25` only. A line with `0.0.0.0:25`, `*:25` or `[::]:25` is a mail server that is open to the network.

4. If the mail server is open and you do not use it, stop it. For Postfix:

   ```bash
   systemctl disable --now postfix
   ```

   If the server must send mail, let Postfix listen on the loopback address only:

   ```bash
   postconf -e 'inet_interfaces = loopback-only'
   systemctl restart postfix
   ```

   The script `server/immediate.sh` shows `WARN` for each mail server that listens on a public address. It offers a change (`systemctl disable --now postfix`) only for Postfix, and only if the unit `postfix` is active. For a different mail server, the work is manual.

Make sure:

```bash
systemctl is-enabled rpcbind.socket rpcbind.service avahi-daemon.service cups.service
ss -tulpn
```

Result: each line of the first command shows `disabled`, `masked` or `not-found`. In the output of `ss`, find each address that is not a loopback address (`127.0.0.x` or `[::1]`). You must know the service of each such line. Cockpit listens on `127.0.0.1:9090`.

[↑ Back to TOC](#table-of-contents)

## 8. Automatic security updates

Attacks on a known defect start a short time after the fix is public. A server that waits for manual updates is open during that time.

RHEL family (AlmaLinux 9 and AlmaLinux 10 use the same package, file and timer names):

```bash
dnf -y install dnf-automatic
sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
       -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf
systemctl enable --now dnf-automatic.timer
```

- Rocky Linux 10, RHEL 10 and AlmaLinux 10 use `dnf` version 4 (4.20), the same as version 9. They do not use `dnf5`.
- The timer `dnf-automatic.timer` uses the settings of `/etc/dnf/automatic.conf`. It starts each day at 06:00:00, with a random delay of up to 60 minutes.
- Do not also enable `dnf-automatic-install.timer`, `dnf-automatic-download.timer` or `dnf-automatic-notifyonly.timer`. Those timers override the settings of the file.
- The default `reboot = never` stays. The server does not reboot automatically.
- Fedora uses `dnf5`, with different package and timer names. Refer to [Fedora Linux](#fedora-linux).

Ubuntu:

```bash
apt-get -y install unattended-upgrades
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF
systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
```

The file `/etc/apt/apt.conf.d/50unattended-upgrades` of the package selects the security updates of the release. Do not change it.

An update of the kernel is active only after a reboot. The automatic updates do not reboot the server. Examine this one time each week, and reboot at a time that you select:

- RHEL family: `needs-restarting -r` shows if a reboot is necessary. Its exit code is `1` if a reboot is necessary.
- Ubuntu: the file `/var/run/reboot-required` exists if a reboot is necessary.

Make sure (RHEL family):

```bash
grep -E '^(upgrade_type|apply_updates)' /etc/dnf/automatic.conf
systemctl is-enabled dnf-automatic.timer
systemctl list-timers dnf-automatic.timer
```

Result: `upgrade_type = security`, `apply_updates = yes`, `enabled`, and a time in the column `NEXT`.

Make sure (Ubuntu):

```bash
apt-config dump APT::Periodic::Unattended-Upgrade
systemctl is-enabled apt-daily.timer apt-daily-upgrade.timer
```

Result: `APT::Periodic::Unattended-Upgrade "1";` and two lines `enabled`.

[↑ Back to TOC](#table-of-contents)

## 9. SELinux or AppArmor

SELinux (RHEL family) and AppArmor (Ubuntu) limit what a process can do, also a process of `root`. If an attacker comes into one service, these systems keep the attacker in that service.

RHEL family:

```bash
getenforce
```

Result: `Enforcing`. Then this step is complete.

If the result is `Permissive`, set the mode now and for the subsequent boots:

```bash
setenforce 1
sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
```

If the result is `Disabled`, do this procedure:

**WARNING:** Make a snapshot before this procedure. Do not stop the server during the relabel. A relabel that did not complete can prevent the boot.

1. Install the SELinux packages. Some images do not have them:

   ```bash
   dnf -y install selinux-policy-targeted policycoreutils grubby
   ```

2. Set the mode `permissive` for the first boot. A server that was `Disabled` has no SELinux labels on its files. In the mode `enforcing`, a boot without correct labels can fail:

   ```bash
   sed -i 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config
   ```

3. Remove the arguments that set SELinux to off from the kernel command line:

   ```bash
   grubby --update-kernel ALL --remove-args selinux
   grubby --update-kernel ALL --remove-args enforcing
   ```

4. Tell the system to write the labels again at the subsequent boot:

   ```bash
   touch /.autorelabel
   ```

5. Reboot:

   ```bash
   systemctl reboot
   ```

   The relabel can take some minutes. The server then reboots a second time automatically. You can see the progress in the console of the provider.

   Before the reboot, the script `server/immediate.sh` shows `WARN` (a reboot is necessary), not `FAIL`, if steps 1 to 4 are done. The same applies after `grubby` removes the arguments from the kernel command line. Thus the necessary reboot does not change the exit code.

6. After the boot, examine the mode and the refused actions:

   ```bash
   getenforce
   journalctl -b --no-pager | grep -i 'avc:.*denied'
   ```

   Result: `Permissive`, and no lines with `denied` for the services that you use.

7. Set the mode `enforcing`:

   ```bash
   setenforce 1
   sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
   ```

Ubuntu:

```bash
aa-enabled
aa-status
```

Result: `aa-enabled` prints `Yes`. `aa-status` shows `apparmor module is loaded.` and a number of profiles in enforce mode.

If AppArmor is not installed or not active:

```bash
apt-get -y install apparmor
systemctl enable --now apparmor
```

If `aa-enabled` prints `No` after that, the kernel command line has `apparmor=0`. Remove that argument from `GRUB_CMDLINE_LINUX` and `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub` and in the files of `/etc/default/grub.d/`. Then run `update-grub` and reboot.
If `aa-enabled` prints `Yes` but the unit `apparmor` is not active, the script `server/immediate.sh` offers `systemctl enable --now apparmor`.
Do not install SELinux on Ubuntu.

Make sure (RHEL family):

```bash
getenforce
grep '^SELINUX=' /etc/selinux/config
grep -E -o '(selinux|enforcing)=[0-9]' /proc/cmdline
```

Result: `Enforcing`, `SELINUX=enforcing`, and no output from the third command.

Make sure (Ubuntu):

```bash
aa-enabled
systemctl is-active apparmor
```

Result: `Yes` and `active`.

[↑ Back to TOC](#table-of-contents)

## 10. Journal, swap, `/tmp` and `/dev/shm`

This step has three parts. Each part is independent of the other parts.

[↑ Back to TOC](#table-of-contents)

### Journal

Without a persistent journal, the logs are lost at each reboot. Then you cannot find the cause of a problem or the tracks of an attack.

All operating systems:

```bash
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/10-hardening.conf <<'EOF'
[Journal]
Storage=persistent
SystemMaxUse=500M
Compress=yes
EOF
systemctl restart systemd-journald
```

The directory `/etc/systemd/journald.conf.d` does not exist on a new server. The `mkdir` command makes it.

Make sure:

```bash
ls -d /var/log/journal
journalctl --disk-usage
```

Result: the directory `/var/log/journal` exists, and the journal uses less than 500 MB.

RHEL family and Fedora: the journal is the only log service. Many provider images also have `rsyslog` active. Then each log line is written two times, and the CIS rule `ensure_journald_and_rsyslog_not_active_together` fails. When the journal is persistent, stop `rsyslog`:

```bash
systemctl disable --now rsyslog
systemctl is-active rsyslog
```

Result: `inactive`. The package `rsyslog` stays installed. No new lines go to `/var/log/messages` and `/var/log/secure`. Use `journalctl`, for example `journalctl -u sshd` or `journalctl -p warning -b`. fail2ban of step 11 reads the journal (`backend = systemd`).

On Ubuntu, keep `rsyslog`. The Ubuntu CIS profile installs and starts it (see [chapter 03](03-workable-server.md#log-service)).

The script `server/immediate.sh` examines `rsyslog` on the RHEL family and Fedora. With `--apply`, it stops `rsyslog` only if the journal is persistent.

[↑ Back to TOC](#table-of-contents)

### Swap

A small VPS without swap stops processes when the memory is full (OOM). On a server with less than 4 GB of memory, a swap file of 2 GB is necessary. On a server with 4 GB of memory or more, we recommend the same swap file.
This procedure is for the file systems ext4 and XFS.

All operating systems:

1. Examine the memory and the swap:

   ```bash
   free -m
   swapon --show
   ```

   If `swapon --show` prints a line, the server has swap. Then this part is complete.

2. Make the swap file with the mode `0600`:

   ```bash
   install -m 0600 /dev/null /swapfile
   dd if=/dev/zero of=/swapfile bs=1M count=2048 conv=notrunc status=progress
   mkswap /swapfile
   swapon /swapfile
   ```

   On the RHEL family with SELinux, run `restorecon /swapfile` before `swapon`. The file must have the label `swapfile_t`.

3. Add the swap file to `/etc/fstab`, so that it is active after a reboot:

   ```bash
   printf '/swapfile  none  swap  sw  0  0\n' >> /etc/fstab
   ```

   If the last line of `/etc/fstab` has no newline, add a newline first. The script `server/immediate.sh` does this, and it keeps a `.bak` copy of `/etc/fstab`.

Make sure:

```bash
swapon --show
stat -c '%a %U' /swapfile
```

Result: a line for `/swapfile` with the size `2G`, and `600 root`.

The script `server/immediate.sh` does this procedure. If the server has no swap, the script shows `FAIL` with less than 4 GB of memory, and `WARN` with 4 GB or more. In the two cases, it offers the same swap file of 2 GB. It does not make the swap file if the file `/swapfile` exists, if the file system of `/` is not ext4 or XFS, or if `/` has less than 3 GB of free space.

[↑ Back to TOC](#table-of-contents)

### Mounts for `/tmp` and `/dev/shm`

All users can write to `/tmp` and `/dev/shm`. Attack programs often start from these directories. The options `nodev`, `nosuid` and `noexec` stop that.
For CIS Level 1, `/tmp` and `/dev/shm` must be separate mounts with these three options.

A separate disk partition for `/tmp` is also correct for CIS. Then do not replace its line in `/etc/fstab` with a `tmpfs` line. Add `nosuid,nodev,noexec` to the options of its own line, then run `findmnt --verify`, `systemctl daemon-reload` and `mount -o remount /tmp`. The script `server/immediate.sh` shows `PASS` for a partition with the three options. For a partition without them, it shows `FAIL` with manual work. It does not remove the line of a partition.

**CAUTION:** With `noexec`, a program that executes a file from `/tmp` fails. Some install programs and some package scripts do this. For such a program, set a different directory for one command:

```bash
mkdir -p ~/.local/tmp
TMPDIR=~/.local/tmp <command>
```

Do not use `/var/tmp` for this. CIS can also mount `/var/tmp` with `noexec`. [Chapter 04](04-podman-stack.md#tmp-and-devshm-with-noexec) uses `~/.local/tmp` for the stack user for the same reason.

**CAUTION:** A `tmpfs` mount is in the memory and in the swap. The files in `/tmp` are lost at each reboot. The value of `size=` is the maximum, not a reservation. On a server with little memory, use a smaller value, for example `size=512M`. On a server with less than 2 GB of memory, the script `server/immediate.sh` writes `size=512M`.

All operating systems:

1. Add these two lines to `/etc/fstab`. If the file already has a line for `/tmp` or `/dev/shm`, change that line:

   ```text
   tmpfs  /tmp      tmpfs  rw,nosuid,nodev,noexec,relatime,mode=1777,size=2G  0  0
   tmpfs  /dev/shm  tmpfs  rw,nosuid,nodev,noexec,relatime                    0  0
   ```

2. Test the file `/etc/fstab`:

   ```bash
   findmnt --verify
   ```

   Result: no errors. Ubuntu shows `0 parse errors, 0 errors`. AlmaLinux can show `Success, no errors or warnings detected`. One warning for the source `/swapfile` is normal. Do not reboot with an error in `/etc/fstab`. The boot can fail.

3. Apply the options to `/dev/shm` immediately:

   ```bash
   systemctl daemon-reload
   mount -o remount /dev/shm
   ```

4. Reboot to apply the mount of `/tmp`. A mount on top of a `/tmp` that is in use hides the files of the programs that run:

   ```bash
   systemctl reboot
   ```

   If `/tmp` is already a `tmpfs` mount (for example on Fedora), `systemctl daemon-reload` and `mount -o remount /tmp` apply the options without a reboot.

The script `server/immediate.sh` tries `mount -o remount /tmp` on each operating system where `/tmp` is already a `tmpfs` mount. If `/tmp` is not a `tmpfs` mount, or if the remount fails, the line in `/etc/fstab` applies at the next reboot. Then the script shows `done, a reboot is necessary`. This is not a failed change.

Make sure:

```bash
findmnt -n -o FSTYPE,OPTIONS /tmp
findmnt -n -o FSTYPE,OPTIONS /dev/shm
```

Result: two lines that start with `tmpfs`. Each line contains `nosuid`, `nodev` and `noexec`.

On Rocky Linux 10, RHEL 10, AlmaLinux 9, AlmaLinux 10 and Ubuntu 26.04, systemd has its own unit `tmp.mount` with `nosuid` and `nodev`, but without `noexec`. On Ubuntu 26.04, that unit is active by default. The line in `/etc/fstab` replaces that unit.

[Chapter 03](03-workable-server.md) gives the settings that keep the server workable after the CIS remediation.

[↑ Back to TOC](#table-of-contents)

## 11. Optional: fail2ban

fail2ban reads the log of `sshd` and blocks an address after some failed logins. With a login by key only, a password attack cannot succeed. Thus fail2ban decreases the noise in the logs and the load on `sshd`. It is not a necessary protection.

AlmaLinux and Rocky Linux (the package is in the EPEL repository):

```bash
dnf -y install epel-release
dnf -y install fail2ban
```

RHEL has no package `epel-release` in its repositories. Enable CodeReady Builder, then install `epel-release` from the Fedora Project. The server must be registered with `subscription-manager`:

```bash
subscription-manager repos --enable "codeready-builder-for-rhel-$(rpm -E %rhel)-$(uname -m)-rpms"
dnf -y install "https://dl.fedoraproject.org/pub/epel/epel-release-latest-$(rpm -E %rhel).noarch.rpm"
dnf -y install fail2ban
```

A RHEL image of a cloud provider with RHUI (pay as you go) is not registered. On such an image, the repository has a different name, for example `codeready-builder-for-rhel-9-rhui-rpms`. Find the name with `dnf repolist --all | grep codeready-builder` and enable it with `dnf config-manager --set-enabled <name>`. The script does this if `subscription-manager` cannot enable the repository.

Ubuntu:

```bash
apt-get -y install fail2ban
```

On Fedora, the package `fail2ban` is in the Fedora repositories. Do not install `epel-release` on Fedora.

On the RHEL family, fail2ban blocks an address with a rule in firewalld. Thus firewalld of [step 6](#6-firewall) must be active. On Ubuntu, fail2ban uses `nftables`. For `backend = systemd`, the package `python3-systemd` is necessary. These two packages are recommended packages of fail2ban. With the default settings, `apt-get` installs them. The script `server/immediate.sh` installs `fail2ban`, `nftables` and `python3-systemd` by name.

All operating systems:

1. Write a minimal configuration for `sshd`:

   ```bash
   cat > /etc/fail2ban/jail.local <<'EOF'
   [DEFAULT]
   bantime = 1h
   findtime = 10m
   maxretry = 5

   [sshd]
   enabled = true
   backend = systemd
   EOF
   ```

   If SSH uses a different port, add the line `port = <port>` to the section `[sshd]`. For more than one port, put commas between them, for example `port = 22,2222`.

   The script `server/immediate.sh` adds this line if `sshd -T` shows a port that is not 22, or with `--ssh-port <port>`. It uses all these ports.

2. Test the configuration:

   ```bash
   fail2ban-client -t
   ```

   Result: `OK: configuration test is successful`.

3. Start the service:

   ```bash
   systemctl enable --now fail2ban
   ```

Make sure:

```bash
systemctl is-active fail2ban
fail2ban-client status sshd
```

Result: `active`, and the status of the jail `sshd` with the number of failed logins and blocked addresses.

To remove a block of an address, run `fail2ban-client set sshd unbanip <address>`.

[↑ Back to TOC](#table-of-contents)

## 12. Backups

A hardened server can still lose its data: a defective disk, an error of an administrator, an attack, or a closed provider account.
The script `server/immediate.sh` has no step 12. This step is your decision and your work.

**WARNING:** A snapshot of the provider is not a backup. It is in the same provider account as the server. If you lose the account, you lose the server and the snapshot.

1. Make a backup that is not on the same server.
2. Keep one copy that is not in the same provider account.
3. Encrypt the backup before it leaves the server. Keep the key in a place that is not the server.
4. Make the backup automatic, with a schedule.
5. Test a restore on a different server. A backup without a restore test is not a backup.
6. Do the restore test again at regular intervals, for example one time each quarter.

On a server with a rootless Podman stack, include the volumes of the stack in the backup. Refer to [chapter 04](04-podman-stack.md#7-backups).

Make sure:

- You know the date and the time of the last backup, and it is not older than your schedule permits.
- You did a restore test, and you have a record of its date and its result.
- One copy is in a place that the provider account cannot delete.

[↑ Back to TOC](#table-of-contents)

## Fedora Linux

`server/immediate.sh` operates on Fedora Linux 44 and higher: Fedora Server and Fedora Workstation. The tests used containers of Fedora 44 and Fedora 45.
Fedora has no CIS scan in this guide. `server/scan.sh` and `server/remediate.sh` stop with the message `No CIS profile`. Do only the steps of this chapter on Fedora.

Use the commands of the RHEL family, with these differences:

- Step 1: Fedora uses `dnf5`. The command `needs-restarting` is a part of `dnf`, from the package `dnf5-plugins`. Do not install `dnf-utils` on Fedora.

  ```bash
  dnf -y upgrade
  dnf -y install dnf5-plugins
  dnf needs-restarting -r
  ```

  The exit code of `dnf needs-restarting -r` is `1` if a reboot is necessary.

- Step 4: the drop-in files of Fedora are `40-redhat-crypto-policies.conf` and `50-redhat.conf`. The file `01-hardening.conf` comes first, thus its values apply. If the installer wrote `01-permitrootlogin.conf`, `01-hardening.conf` also comes first. If a file comes before `01-hardening.conf`, for example `00-local.conf`, and weakens a value, sshd uses its value. Then the script shows `FAIL` with the name of the file (see step 4).
- Step 6: the default zone of Fedora Server is `FedoraServer`. It permits `ssh`, `dhcpv6-client` and `cockpit`. The zone `public` of Fedora also permits `mdns` (`5353/udp`). The script removes all of them except `ssh`, as on each server (see [Only SSH and the listed ports](#only-ssh-and-the-listed-ports)).
- Step 7: Fedora Server enables `cockpit.socket` on port `9090` of all addresses. The drop-in of [step 7](#cockpit-on-the-loopback-address) limits it to `127.0.0.1:9090`.
- Step 8: the package is `dnf5-plugin-automatic` and the timer is `dnf5-automatic.timer`. The file `/etc/dnf/automatic.conf` does not exist after the installation. Copy it from the default file of `dnf5`:

  ```bash
  dnf -y install dnf5-plugin-automatic
  test -f /etc/dnf/automatic.conf || cp /usr/share/dnf5/dnf5-plugins/automatic.conf /etc/dnf/automatic.conf
  sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
         -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf
  systemctl enable --now dnf5-automatic.timer
  ```

  `dnf5 automatic` reads `/etc/dnf/automatic.conf`. Its values have priority over `/etc/dnf/dnf5-plugins/automatic.conf`. The timer `dnf-automatic.timer` is an alias of `dnf5-automatic.timer`. Fedora has no timers `dnf-automatic-install.timer`, `dnf-automatic-download.timer` or `dnf-automatic-notifyonly.timer`.

- Step 9: SELinux is the same as on the RHEL family. Use `grubby` for the kernel options.
- Step 10: Fedora has swap in the memory with zram (`/dev/zram0`). `swapon --show` shows it, and the script accepts it as swap. Fedora mounts `/tmp` as `tmpfs` with the unit `tmp.mount`, with `nosuid` and `nodev`, but without `noexec`. The line in `/etc/fstab` replaces that unit. Because `/tmp` is already a `tmpfs` mount, the script tries `mount -o remount /tmp`. If the remount fails, the line applies at the next reboot, and the script shows `done, a reboot is necessary`. A remount that operates was not tested: a rootless container does not permit it.
- Step 11: install `fail2ban` from the Fedora repositories, without EPEL. The package `fail2ban-firewalld` sets `banaction = firewallcmd-rich-rules`. Thus fail2ban blocks addresses with rules in firewalld.

[↑ Back to TOC](#table-of-contents)

### Fedora Workstation

Fedora Workstation is a desktop, not a server. The script does not remove the functions of the desktop.

- Step 4: the package `openssh-server` is installed, but `sshd` is disabled. The script examines the configuration, and it does not start `sshd`. If `sshd` is not installed, the script does not install it. If SSH is necessary, do steps 3 and 4 first. Then run `systemctl enable --now sshd`.
- Step 6: the default zone `FedoraWorkstation` opens the ports `1025-65535` for TCP and for UDP. Thus each service on such a port is open to the network. The script shows a `WARN` line. With `--apply`, it asks before it makes `public` the default zone. It adds the SSH rules to the zone `public` first.

  ```bash
  firewall-cmd --info-zone=public
  firewall-cmd --permanent --zone=public --add-service=ssh
  firewall-cmd --reload
  firewall-cmd --set-default-zone=public
  firewall-cmd --get-active-zones
  ```

  A connection of NetworkManager can have its own zone. Then the default zone does not apply to that connection. `firewall-cmd --get-active-zones` shows the zone of each interface.

- Step 7: the script shows `avahi-daemon` and `cups` as `INFO` lines. It does not disable them. Printers and the discovery of devices in the network use them. Disable them only if you do not use these functions.
- Step 8: GNOME Software (PackageKit) can download updates and install them at a reboot (offline updates). Use one method only: `dnf5-automatic.timer`, or the automatic updates of GNOME Software. The script shows an `INFO` line, and `WARN` lines in the place of `FAIL` lines for `dnf-automatic`. It does not change GNOME Software.

[↑ Back to TOC](#table-of-contents)

## Result

After this chapter, all lines of this table must be true. Without `--apply`, `server/immediate.sh` shows the result of steps 0 to 10. With `--only 11`, it shows the result of step 11. It does not examine step 12.

| Step | What must be true | Command |
|------|-------------------|---------|
| 0 | You have a snapshot. The console operates. The VPS is not of the container type. | `systemd-detect-virt` |
| 1 | All packages are up to date. No reboot is necessary. | `dnf check-update`, `needs-restarting -r` (Fedora: `dnf needs-restarting -r`) or `apt-get -s full-upgrade`, `ls /var/run/reboot-required` |
| 2 | `root` has a new password. The time zone is UTC. The clock is synchronized. The host name is set. | `timedatectl show -p Timezone -p NTPSynchronized`, `hostnamectl hostname` |
| 3 | The admin user logs in with an SSH key and can use `sudo` with a password. | `ssh -o PasswordAuthentication=no <admin>@<server>`, `sudo -v` |
| 4 | `root` cannot log in through SSH. A password login is not possible. | `sshd -T \| grep -iE '^(permitrootlogin\|passwordauthentication\|kbdinteractiveauthentication\|maxauthtries\|allowusers)'` |
| 5 | No unknown keys, users or agents. No `NOPASSWD` rule. | `grep -r NOPASSWD /etc/sudoers /etc/sudoers.d` |
| 6 | The firewall is active for IPv4 and IPv6. Only the SSH port is open. | `firewall-cmd --list-all` or `ufw status verbose`, `nmap -Pn -4`, `nmap -Pn -6` |
| 7 | No service that is not necessary listens on a public address. | `ss -tulpn` |
| 8 | The security updates are automatic. | `systemctl is-enabled dnf-automatic.timer` (Fedora: `dnf5-automatic.timer`) or `apt-config dump APT::Periodic::Unattended-Upgrade` |
| 9 | SELinux is `Enforcing`, or AppArmor is active. | `getenforce` or `aa-enabled` |
| 10 | The journal is persistent. The server has swap. `/tmp` and `/dev/shm` have `nodev`, `nosuid` and `noexec`. | `ls -d /var/log/journal`, `swapon --show`, `findmnt -n -o OPTIONS /tmp`, `findmnt -n -o OPTIONS /dev/shm` |
| 11 | Optional: fail2ban is active for `sshd`. | `fail2ban-client status sshd` |
| 12 | A backup exists in a different place. A restore test passed. | Your backup tool |

[↑ Back to TOC](#table-of-contents)

## Next

Make a new snapshot of the server at the provider. Then continue with [chapter 02: OpenSCAP and CIS Level 1](02-openscap-cis-l1.md).

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
