# Chapter 03: A workable server

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

The CIS profile of [chapter 02](02-openscap-cis-l1.md) makes the server more secure. Some of its rules can also stop your work or stop a recovery.
This chapter gives the tailoring that keeps the server workable, the reason for each change, and the work that you do by hand.
It also gives the recovery procedures and the regular operation tasks.

Rules for this chapter:

- Read this chapter before [step 6](02-openscap-cis-l1.md#6-apply-the-remediation) of chapter 02.
- Run the commands on the server as `root`, unless the text says "on your computer". Log in as the admin user and run `sudo -i`.
- "RHEL family" is Rocky Linux, RHEL and AlmaLinux, versions 9 and 10. The main targets of this guide are Rocky Linux 10 and RHEL 10.
- This chapter applies to the RHEL family and Ubuntu 24.04 LTS. Ubuntu 26.04 LTS and Fedora Linux have no CIS scan in this guide. Thus this chapter does not apply to them.
- Replace the values in `<...>` with your own values: `<admin>` is the name of the admin user, `<user>` is a user name, `<stamp>` is the time in a file name.
- The rule IDs in this chapter are without the prefix `xccdf_org.ssgproject.content_rule_`.
- The facts about the content are for the SCAP Security Guide 0.1.83 on Rocky Linux 10 and RHEL 10, and 0.1.82 on AlmaLinux and Ubuntu 24.04. A different version can have different rules.
- Make sure of each change on a test VPS from a snapshot before you change a production server.

## Table of Contents

- [What the tailoring changes](#what-the-tailoring-changes)
  - [Rule counts](#rule-counts)
- [Tailored rules: reason, risk and control](#tailored-rules-reason-risk-and-control)
  - [Boot loader password](#boot-loader-password)
  - [Upload of the journal](#upload-of-the-journal)
  - [Firewall value on Ubuntu](#firewall-value-on-ubuntu)
- [Values that stay](#values-that-stay)
- [Effects on the daily work](#effects-on-the-daily-work)
  - [Items that were not tested on a VPS](#items-that-were-not-tested-on-a-vps)
- [Rules that you correct by hand](#rules-that-you-correct-by-hand)
  - [Decide for each rule](#decide-for-each-rule)
  - [Lists for each operating system](#lists-for-each-operating-system)
  - [Accounts and groups](#accounts-and-groups)
  - [Root password](#root-password)
  - [File ownership and files in home directories](#file-ownership-and-files-in-home-directories)
  - [PATH of root](#path-of-root)
  - [Partitions](#partitions)
  - [SSH access](#ssh-access)
  - [Mail](#mail)
  - [PAM on version 10](#pam-on-version-10)
  - [Log service on the RHEL family](#log-service-on-the-rhel-family)
  - [Known failures](#known-failures)
- [Firewall, time and log service on Ubuntu](#firewall-time-and-log-service-on-ubuntu)
  - [ufw as the firewall](#ufw-as-the-firewall)
  - [Time service](#time-service)
  - [Log service](#log-service)
- [Rules that you must not add](#rules-that-you-must-not-add)
- [Add your own tailoring line](#add-your-own-tailoring-line)
- [Recovery](#recovery)
  - [Console of the provider](#console-of-the-provider)
  - [SSH does not let you log in](#ssh-does-not-let-you-log-in)
  - [Undo an SSH drop-in file](#undo-an-ssh-drop-in-file)
  - [faillock locks a user](#faillock-locks-a-user)
  - [The server does not start](#the-server-does-not-start)
  - [Rescue system of the provider](#rescue-system-of-the-provider)
  - [Restore the snapshot](#restore-the-snapshot)
- [Operation tasks](#operation-tasks)
  - [Schedule](#schedule)
  - [Updates and reboots](#updates-and-reboots)
  - [Failed units](#failed-units)
  - [Log size](#log-size)
  - [Disk space alarm](#disk-space-alarm)
  - [AIDE reports](#aide-reports)
  - [Backups](#backups)
- [Next](#next)

## What the tailoring changes

The tailoring of this guide is small. It removes the boot loader password, it removes the upload of the journal to a log server, and on Ubuntu it sets the firewall to `ufw`.
All other rules of the CIS Level 1 Server profile stay selected. All other values of the profile stay.

| File | Line | OS | Effect |
|------|------|----|--------|
| `tailoring/rhel.unselect` | `grub2_password` | RHEL family | The scan and the fix script do not use the boot loader password. |
| `tailoring/rhel.unselect` | `service_systemd-journal-upload_enabled` | RHEL family | The fix script does not enable `systemd-journal-upload.service`. A single VPS has no log server. |
| `tailoring/ubuntu.unselect` | `service_systemd-journal-upload_enabled`, `systemd_journal_upload_url`, `systemd_journal_upload_server_tls` | Ubuntu 24.04 | The same. The fix does not write the placeholder `URL=remotelogserver`. |
| `tailoring/ubuntu.unselect` | `grub2_password` | Ubuntu 24.04 | The same. |
| `tailoring/ubuntu.unselect` | `grub2_uefi_password` | Ubuntu 24.04 | The same, for a VPS that starts with UEFI. |
| `tailoring/rhel.values` | (no line) | RHEL family | The values of the profile stay. |
| `tailoring/ubuntu.values` | `var_network_filtering_service=ufw` | Ubuntu 24.04 | The firewall rules use `ufw`. Without this line, the profile uses `nftables` and the fix removes `ufw`. |

The tailoring does not remove a rule only because the rule has no automatic fix. You correct those rules by hand. See [Rules that you correct by hand](#rules-that-you-correct-by-hand).

[↑ Back to TOC](#table-of-contents)

### Rule counts

The tailored profile has all rules of the profile, less the rules of the file `.unselect`.

| OS | Tailored profile ID | Rules of the tailored profile |
|----|---------------------|-------------------------------|
| Rocky Linux 10, RHEL 10 | `xccdf_org.ssgproject.content_profile_cis_server_l1_customized` | 322 of 324 |
| Rocky Linux 9, RHEL 9 | `xccdf_org.ssgproject.content_profile_cis_server_l1_customized` | Not tested |
| AlmaLinux 9 | `xccdf_org.ssgproject.content_profile_cis_server_l1_customized` | 294 of 295 |
| AlmaLinux 10 | `xccdf_org.ssgproject.content_profile_cis_server_l1_customized` | 322 of 324 |
| Ubuntu 24.04 | `xccdf_org.ssgproject.content_profile_cis_level1_server_customized` | 403 of 408 |

The RHEL family has one file for versions 9 and 10. The profile of version 10 has both rules of the file. The profile of AlmaLinux 9 has only `grub2_password`: it does not select `service_systemd-journal-upload_enabled`. Thus one rule is not selected on AlmaLinux 9, and two rules on version 10.
For Rocky Linux 9 and RHEL 9, expect one rule that is not selected, and a number of rules near the number of AlmaLinux 9.

[↑ Back to TOC](#table-of-contents)

## Tailored rules: reason, risk and control

Each change of the tailoring decreases the protection, or changes the method of the protection. The sections below give the reason, the risk and the compensating control for each change.

[↑ Back to TOC](#table-of-contents)

### Boot loader password

Rules: `grub2_password` (RHEL family and Ubuntu 24.04) and `grub2_uefi_password` (Ubuntu 24.04).

| Item | Text |
|------|------|
| What the rule does | The rule wants a password for the GRUB menu. Without the password, a person at the console can edit a boot entry. |
| Reason for the change | The VPS starts through the console of the provider. Physical access to a VPS is not possible. A boot loader password can stop a recovery from that console, for example a start in rescue mode. If you lose the password, only the rescue system of the provider can help. |
| Risk | A person with access to the console of the provider can edit the boot entry and start the server in single-user mode or rescue mode. |
| Compensating control 1 | Protect the account at the provider: a strong password, multi-factor authentication, and few users. The console is a part of this account. |
| Compensating control 2 | The rules `ensure_root_password_configured` (RHEL family) and `ensure_root_access_controlled` (Ubuntu) stay selected. With a root password, rescue mode and emergency mode ask for that password. See [Root password](#root-password). |
| Compensating control 3 | The provider and each person with the provider account can start a rescue image or mount the disk. A boot loader password does not stop this. Thus the boot loader password adds little protection on a VPS. |
| Advantage for the recovery | You can add `systemd.unit=rescue.target` to the boot entry from the console. See [The server does not start](#the-server-does-not-start). |

[↑ Back to TOC](#table-of-contents)

### Upload of the journal

Rules: `service_systemd-journal-upload_enabled` (RHEL family version 10 and Ubuntu 24.04), `systemd_journal_upload_url` and `systemd_journal_upload_server_tls` (Ubuntu 24.04). The profile of AlmaLinux 9 does not select these rules.

| Item | Text |
|------|------|
| What the rule does | The rule wants the service `systemd-journal-upload.service` enabled and active. The service sends the journal to a log server. |
| Reason for the change | A single VPS has no log server. On the RHEL family, the fix enables the service, but it does not set the URL of a log server. On Ubuntu 24.04, the fix writes the placeholder `URL=remotelogserver` in `/etc/systemd/journal-upload.conf.d/60-journald_upload.conf`, and the upload fails too. Without the URL in `/etc/systemd/journal-upload.conf`, the service fails at each start, and `systemctl --failed` shows it. The rule stays `fail` in each scan. The test on a Rocky Linux 10 VM showed this. A container test cannot show it: the fix does nothing in a container. |
| Risk | The logs are only on the server. A person who gets root access can change or remove them. |
| Compensating control 1 | The journal is persistent (rule `journald_storage`, and chapter 01, [step 10](01-immediate-steps.md#journal)). The rules for the journal and the log files stay selected. |
| Compensating control 2 | Put `/var/log/journal` in the backup. Then a copy of the logs is outside the server. See [Backups](#backups). |
| If you have a log server | Remove the lines from `tailoring/rhel.unselect` or `tailoring/ubuntu.unselect`. Set `URL=` in `/etc/systemd/journal-upload.conf` and the certificates, then run the remediation again. |

The rules `package_systemd-journal-remote_installed` and `socket_systemd-journal-remote_disabled` stay selected. The package is installed, and the socket that receives logs stays off.

A server that had the remediation before this change has the service enabled. Disable it:

```bash
systemctl disable --now systemd-journal-upload.service
systemctl reset-failed systemd-journal-upload.service
```

On Ubuntu 24.04, also remove the placeholder file:

```bash
rm -f /etc/systemd/journal-upload.conf.d/60-journald_upload.conf
```

Result: `systemctl --failed` does not show the service.

[↑ Back to TOC](#table-of-contents)

### Firewall value on Ubuntu

Line: `var_network_filtering_service=ufw` in `tailoring/ubuntu.values`.

| Item | Text |
|------|------|
| What the value does | The value selects the firewall program for the firewall rules of the profile. The possible values are `iptables`, `nftables`, `firewalld` and `ufw`. |
| Reason for the change | Chapter 01 uses `ufw`. The profile sets `nftables`. With `nftables`, the fix of `package_ufw_removed` removes the package `ufw`, and the firewall of chapter 01 is gone. |
| Risk | No rule of the profile is removed. The rules for `ufw` replace the rules for `nftables`. The protection stays the same. |
| Compensating control | The rules for `ufw` stay selected: `check_ufw_active`, `set_ufw_loopback_traffic`, `set_ufw_default_rule` and `ufw_rules_for_open_ports`. `server/remediate.sh` stops if the fix script does not set this value. |

See [Firewall, time and log service on Ubuntu](#firewall-time-and-log-service-on-ubuntu).

[↑ Back to TOC](#table-of-contents)

## Values that stay

The tailoring does not change these values. The values come from the profile. The fix scripts of the three operating systems show them.

| Item | RHEL family | Ubuntu 24.04 |
|------|-------------|--------------|
| Firewall | `firewalld` | `ufw` (the tailoring) |
| Time service | `chrony` | `systemd-timesyncd` |
| Lock after failed logins (`pam_faillock`) | 5 failures, 15 minutes | 4 failures, 15 minutes |
| Shell timeout (`TMOUT`) | 900 seconds (15 minutes) | 900 seconds (15 minutes) |
| umask | `027` | `027` |
| Minimum password length | 14 | 14 |
| Password hash (`ENCRYPT_METHOD` in `/etc/login.defs`) | YESCRYPT (Rocky Linux 10, RHEL 10, AlmaLinux 10), SHA512 (AlmaLinux 9) | SHA512 |
| SSH `ClientAliveInterval` | 300 seconds | 300 seconds |
| SSH `ClientAliveCountMax` | 1 | 3 |
| SSH `MaxAuthTries` | 4 | 4 |
| `sudo` timeout of the password | 15 minutes | 15 minutes |
| `sudo` log file | `/var/log/sudo.log` | `/var/log/sudo.log` |
| Group for `su` | `sugroup`, without members | `sugroup`, without members |

The profile does not lock `root` after failed logins. No fix sets `even_deny_root`. Thus the console login as `root` stays available.

[↑ Back to TOC](#table-of-contents)

## Effects on the daily work

The remediation changes how you work on the server. Read this table before the remediation.

| Change | Effect | What you do |
|--------|--------|-------------|
| `TMOUT=900`, read-only (`accounts_tmout`) | A shell without input for 15 minutes at the prompt closes. A command that runs in the foreground does not stop. You cannot change `TMOUT` in the shell. | Start long work as a unit: `systemd-run --unit=<name> <command>`. Read its output with `journalctl -u <name>`. |
| Lock after failed logins | After 5 wrong passwords (RHEL family) or 4 (Ubuntu), the account is locked for 15 minutes. The lock applies to `sudo` and to the console login. | Wait 15 minutes, or reset the counter. See [faillock locks a user](#faillock-locks-a-user). |
| `sudo` (`sudo_require_reauthentication`, `sudo_custom_logfile`, `sudo_add_use_pty`) | `sudo` asks for the password again after 15 minutes. Each command goes to `/var/log/sudo.log`. | Rotate the log file. See [Log size](#log-size). |
| Empty group for `su` (`use_pam_wheel_group_for_su`, `ensure_pam_wheel_group_empty`) | Only members of `sugroup` can use `su`. The group has no members. Thus `su` does not operate for a user. | Use `sudo -i`. For the stack user of chapter 04, see [chapter 04](04-podman-stack.md#why-su-and-plain-sudo-do-not-operate). |
| umask `027` | New files have the mode `0640`, new directories `0750`. Other users cannot read them. | For files in a container image, see [chapter 04](04-podman-stack.md#umask-027). |
| `/etc/cron.allow` (`file_cron_allow_exists`, `file_cron_deny_not_exist`) | The fix makes an empty `/etc/cron.allow`. Only `root` can use `crontab`. | Use systemd timers. If a user must use `crontab`, add the name to `/etc/cron.allow`. |
| Banner (`banner_etc_issue_cis`, `banner_etc_issue_net_cis`, `sshd_enable_warning_banner_net`) | The console and SSH show `Authorized users only. All activity may be monitored and reported.` before the login. | Nothing. A script that reads the SSH output must ignore the banner. |
| `noexec` on `/tmp` and `/dev/shm` | A program in `/tmp` does not start. Chapter 01 sets this. | Set `TMPDIR=/var/tmp` for a build tool that starts programs from `/tmp`. |
| Strong SSH algorithms on Ubuntu (`sshd_use_strong_ciphers`, `sshd_use_strong_kex`, `sshd_use_strong_macs`) | The server accepts only a short list of algorithms. An old SSH client cannot connect. | Use a current SSH client. See [SSH does not let you log in](#ssh-does-not-let-you-log-in). |
| `MaxAuthTries 4` (`sshd_set_max_auth_tries`) | An SSH agent with many keys can fail before it tries the correct key. | Use `ssh -o IdentitiesOnly=yes -i <key>`. |
| `kernel.yama.ptrace_scope` (`sysctl_kernel_yama_ptrace_scope`) | A user cannot attach `strace` or `gdb` to a process that is not its child. | Run the debugger as `root`. |
| IP forwarding off | The kernel does not route packets. A rootless Podman stack operates. | See [chapter 04](04-podman-stack.md#ip-forward). |
| AIDE (`aide_build_database`) | AIDE reports each changed file, also after an update. | Read the report and make the database again. See [AIDE reports](#aide-reports). |

[↑ Back to TOC](#table-of-contents)

### Items that were not tested on a VPS

The tests for this guide used containers. A container has no kernel, no boot loader and no real login. Make sure of these items on a test VPS from a snapshot:

- The PAM fixes with a real login: SSH, `sudo` and the console. On Ubuntu, the fixes use `pam-auth-update`. A container test showed conflicts with the profiles of `pam-auth-update` for `accounts_password_pam_dcredit` and `accounts_passwords_pam_faillock_deny`.
- The time of the first AIDE database. On a disk with many files, it can continue for many minutes.
- On Ubuntu, the packages that the AIDE fix installs. In a container, the installation of AIDE also installed `systemd-resolved`. Make sure that DNS operates after the remediation.
- The reboot after the remediation.
- The sysctl fixes and the mount fixes.

[↑ Back to TOC](#table-of-contents)

## Rules that you correct by hand

Some rules have no automatic fix. The fix script has a line `IS MISSING` for each of these rules. These rules stay selected. You examine each rule and correct the server by hand.

[↑ Back to TOC](#table-of-contents)

### Decide for each rule

1. Show the rules without a fix:

   ```bash
   grep 'IS MISSING' /root/hardening/fix_<stamp>.sh
   ```

   Result: one line for each rule, for example `FIX FOR THIS RULE 'xccdf_org.ssgproject.content_rule_partition_for_tmp' IS MISSING!`.

2. Find the rule in the report of the last scan. If the result is `pass` or `notapplicable`, do nothing for this rule.
3. If the result is `fail`, find the group of the rule in the lists below.
4. Do the procedure of the group.
5. Scan again:

   ```bash
   sudo ./server/scan.sh
   ```

   Result: the rule has the result `pass`. If it still fails and you cannot correct it, write it in the list of [Known failures](#known-failures).

Use this table for the decision. It gives more detail for the rules without a fix than the table in [step 3](02-openscap-cis-l1.md#3-read-the-report) of chapter 02.

| Result of your examination | What you do |
|----------------------------|-------------|
| The server can satisfy the rule. | Correct it by hand with the procedure of its group. |
| The rule is correct, but the value does not agree with your server. | Change the value in the file `.values`. See [Add your own tailoring line](#add-your-own-tailoring-line). |
| The server cannot satisfy the rule, for example a separate partition. | Keep the rule selected. Write it in the list of [Known failures](#known-failures). |
| The rule stops a function that you must have, and a different control gives the same protection. | Remove it with a line in the file `.unselect`. Write the reason, the risk and the control. |

[↑ Back to TOC](#table-of-contents)

### Lists for each operating system

The rules without an automatic fix for the tailored profile. The content is 0.1.83 on Rocky Linux 10 and RHEL 10, and 0.1.82 on AlmaLinux and Ubuntu:

| Group | AlmaLinux 9 | Rocky Linux 10, RHEL 10, AlmaLinux 10 | Ubuntu 24.04 |
|-------|-------------|--------------|--------------|
| [Accounts and groups](#accounts-and-groups) | `accounts_password_all_shadowed`, `accounts_password_last_change_is_in_past`, `accounts_root_gid_zero`, `account_unique_id`, `account_unique_name`, `gid_passwd_group_same`, `groups_no_zero_gid_except_root`, `group_unique_id`, `no_invalid_shell_accounts_unlocked` | The same, and `group_unique_name` | The same as version 10 |
| [Root password](#root-password) | `ensure_root_password_configured` | `ensure_root_password_configured` | `ensure_root_access_controlled` |
| [File ownership and files in home directories](#file-ownership-and-files-in-home-directories) | `file_permissions_ungroupowned`, `no_files_unowned_by_user`, `no_forward_files`, `no_netrc_files` | `no_files_or_dirs_ungroupowned`, `no_files_or_dirs_unowned_by_user`, `no_forward_files`, `no_netrc_files`, `no_rhost_files` | `file_permissions_ungroupowned`, `no_files_unowned_by_user`, `no_forward_files`, `no_netrc_files` |
| [PATH of root](#path-of-root) | `accounts_root_path_dirs_no_write`, `no_dirs_unowned_by_root`, `root_path_all_dirs`, `root_path_no_dot` | `accounts_root_path_dirs_no_write`, `root_path_no_dot` | The same as AlmaLinux 9 |
| [Partitions](#partitions) | `partition_for_dev_shm`, `partition_for_tmp` | The same | The same |
| [SSH access](#ssh-access) | `sshd_limit_user_access` | The same | The same |
| [Mail](#mail) | `has_nonlocal_mta` | The same | The same |
| [PAM on version 10](#pam-on-version-10) | (none) | `accounts_password_pam_unix_enabled` | (none) |
| [Log service on the RHEL family](#log-service-on-the-rhel-family) | `ensure_journald_and_rsyslog_not_active_together` | The same | (none) |
| [Firewall, time and log service on Ubuntu](#firewall-time-and-log-service-on-ubuntu) | (none) | (none) | `firewall_single_service_active`, `ip6tables_rules_for_open_ports`, `iptables_rules_for_open_ports`, `logging_services_active`, `nftables_ensure_default_deny_policy`, `ntp_single_service_active`, `set_ip6tables_default_rule`, `set_iptables_default_rule`, `set_ufw_default_rule`, `ufw_rules_for_open_ports` |
| Number of rules | 23 | 24 | 33 |

A new version of the content can add a fix or remove one. Always use the `IS MISSING` lines of your own fix script.

Rocky Linux 10, RHEL 10 and AlmaLinux 10 have the same 24 rules. This was tested in containers.
Rocky Linux 9 and RHEL 9 were not tested. Expect the list of the column AlmaLinux 9. Use the procedure of each group for all operating systems of the RHEL family.

[↑ Back to TOC](#table-of-contents)

### Accounts and groups

The commands are the same on the RHEL family and on Ubuntu. Each command shows nothing if the rule passes.

| Rule | Examine | Correct |
|------|---------|---------|
| `accounts_password_all_shadowed` | `awk -F: '$2 != "x" {print $1}' /etc/passwd` | `pwconv` moves the password hashes to `/etc/shadow`. |
| `accounts_root_gid_zero` | `awk -F: '$1 == "root" {print $4}' /etc/passwd` | The result must be `0`. If not: `usermod -g 0 root`. |
| `groups_no_zero_gid_except_root` | `awk -F: '$3 == 0 && $1 != "root" {print $1}' /etc/group` | Give the group a new ID: `groupmod -g <new-gid> <group>`. |
| `account_unique_name` | `cut -d: -f1 /etc/passwd \| sort \| uniq -d` | Remove or rename the second account with `vipw`. |
| `account_unique_id` | `cut -d: -f3 /etc/passwd \| sort \| uniq -d` | Give one account a new ID: `usermod -u <new-uid> <user>`. |
| `group_unique_name` | `cut -d: -f1 /etc/group \| sort \| uniq -d` | Remove or rename the second group with `vigr`. |
| `group_unique_id` | `cut -d: -f3 /etc/group \| sort \| uniq -d` | Give one group a new ID: `groupmod -g <new-gid> <group>`. |
| `gid_passwd_group_same` | `awk -F: 'NR == FNR {g[$3] = 1; next} !($4 in g) {print $1, $4}' /etc/group /etc/passwd` | Make the group: `groupadd -g <gid> <group>`. Or set a different group: `usermod -g <group> <user>`. |
| `accounts_password_last_change_is_in_past` | See the command below the table. | Set the date of the last change to today: `chage -d "$(date -u +%Y-%m-%d)" <user>`. |
| `no_invalid_shell_accounts_unlocked` | See the command below the table. | Lock the account: `usermod -L <user>`. |

Examine the date of the last password change. The command shows each account with a date after today:

```bash
awk -F: -v today="$(( $(date -u +%s) / 86400 ))" '$3 > today {print $1, $3}' /etc/shadow
```

Examine the accounts with a shell that is not in `/etc/shells`:

```bash
awk -F: 'NR == FNR {s[$1] = 1; next} !($7 in s) {print $1}' /etc/shells /etc/passwd | while read -r u; do passwd -S "$u"; done
```

Result: one line for each account. The second field must be `L` or `LK`. `P` or `PS` shows an account with a password that is not locked.
On the RHEL family, `/etc/shells` does not contain `/sbin/nologin`. Thus the list also shows the system accounts. They are locked by default.

**CAUTION:** Do not change the user ID of an account while its processes operate. Stop the services of the account first. After `usermod -u`, `usermod` changes the owner of the files in the home directory, but not of files in other directories.

[↑ Back to TOC](#table-of-contents)

### Root password

Rules: `ensure_root_password_configured` (RHEL family) and `ensure_root_access_controlled` (Ubuntu).
The rescue mode and the emergency mode ask for the root password. Without a root password, the console can give a root shell without a password, or no shell at all.

1. Show the state of the root password:

   ```bash
   passwd -S root
   ```

   Result: the second field is `PS` (RHEL family) or `P` (Ubuntu). The root account has a password.
   If the second field is `LK` or `L`, the account is locked.

2. If the account has no password or is locked, set a password:

   ```bash
   passwd root
   ```

3. Keep the password in your password manager. You type it in the console of the provider. See [Console of the provider](#console-of-the-provider).

**WARNING:** Do not lock the root account. Without the root password, the console of the provider does not let you log in, and only the rescue system can help.

[↑ Back to TOC](#table-of-contents)

### File ownership and files in home directories

Rules: `file_permissions_ungroupowned`, `no_files_unowned_by_user`, `no_files_or_dirs_ungroupowned`, `no_files_or_dirs_unowned_by_user`, `no_forward_files`, `no_netrc_files` and `no_rhost_files`.
The commands are the same on the RHEL family and on Ubuntu.

1. Show the files without a known owner or group on the local file systems:

   ```bash
   for m in $(findmnt -n -l -k -it "$(awk '/nodev/ {print $2}' /proc/filesystems | paste -sd,)" -o TARGET); do
     find "$m" -xdev \( -nouser -o -nogroup \) -print 2>/dev/null
   done
   ```

   Result: no line, or a list of files.

2. If the list shows files in `~<user>/.local/share/containers`, this is expected for rootless Podman. Their owners are the subordinate IDs of the user. Do not change these files. See [chapter 04](04-podman-stack.md#files-in-the-container-storage).
3. To show the list without the container storage, use this command:

   ```bash
   for m in $(findmnt -n -l -k -it "$(awk '/nodev/ {print $2}' /proc/filesystems | paste -sd,)" -o TARGET); do
     find "$m" -xdev -path '/home/*/.local/share/containers' -prune -o \( -nouser -o -nogroup \) -print 2>/dev/null
   done
   ```

4. For each other file, find the cause. A package that you removed or a user that you deleted can leave files.
5. Give the file a known owner and group, or delete it:

   ```bash
   chown <user>:<group> <file>
   ```

6. Show the files `.forward`, `.netrc` and `.rhosts` in the home directories:

   ```bash
   awk -F: '{print $6}' /etc/passwd | sort -u | while read -r h; do ls -d "$h"/.forward "$h"/.netrc "$h"/.rhosts 2>/dev/null; done
   ```

7. Delete each file that the list shows. A `.netrc` file can contain passwords. Move the passwords to a safe place first.

If only files in the container storage stay, write the rule in the list of [Known failures](#known-failures).

[↑ Back to TOC](#table-of-contents)

### PATH of root

Rules: `accounts_root_path_dirs_no_write`, `no_dirs_unowned_by_root`, `root_path_all_dirs` and `root_path_no_dot`.
Each directory in the `PATH` of `root` must exist, and `root` must own it. The group and other users must not have write access. The `PATH` must not contain `.` or an empty entry.

1. Log in as `root` with `sudo -i`.
2. Show each directory of the `PATH`, its mode and its owner:

   ```bash
   echo "$PATH" | tr ':' '\n' | while read -r d; do stat -L -c '%A %U %n' "$d"; done
   ```

   Result: one line for each directory. A line `stat: cannot statx` shows a directory that does not exist.

3. Correct each problem:

   | Problem | Correction |
   |---------|------------|
   | The directory does not exist. On AlmaLinux 9, the `PATH` of `root` contains `/root/.local/bin` and `/root/bin`. | Make the directories: `install -d -m 0700 /root/bin /root/.local/bin`. Or remove them from the `PATH` in `/root/.bashrc`. |
   | The owner is not `root`. | `chown root:root <directory>` |
   | The group or other users can write. | `chmod go-w <directory>` |
   | The `PATH` contains `.` or `::`. | Find the line in `/root/.bashrc`, `/root/.bash_profile`, `/root/.profile` and `/etc/profile.d/`. Remove the entry. |

4. Log in again with `sudo -i` and do step 2 again.

The result of the scan depends on the `PATH` of the shell that starts the scan. Start the scan from the same type of shell each time.

[↑ Back to TOC](#table-of-contents)

### Partitions

Rules: `partition_for_tmp` and `partition_for_dev_shm`.

A VPS has one disk with one root partition. A script cannot make a new partition on a disk that is in use. Chapter 01, [step 10](01-immediate-steps.md#mounts-for-tmp-and-devshm), mounts `/tmp` and `/dev/shm` as `tmpfs` with the options `nodev`, `nosuid` and `noexec`.
The rules for the mount options pass with these mounts. The rules for a separate partition can still fail.

1. Make sure that the mounts have the options:

   ```bash
   findmnt -n -o TARGET,FSTYPE,OPTIONS /tmp /dev/shm
   ```

   Result: two lines with `tmpfs` and the options `nosuid`, `nodev` and `noexec`.

2. If a partition rule still fails, write it in the list of [Known failures](#known-failures).

[↑ Back to TOC](#table-of-contents)

### SSH access

Rule: `sshd_limit_user_access`.

The rule wants a line `AllowUsers`, `AllowGroups`, `DenyUsers` or `DenyGroups`. Chapter 01, [step 4](01-immediate-steps.md#4-ssh-daemon), writes `AllowUsers <admin>` in `/etc/ssh/sshd_config.d/01-hardening.conf`. The fix script does not write a line `AllowUsers`, and it does not remove your line.

1. Show the line:

   ```bash
   sshd -T | grep -i '^allowusers'
   ```

   Result: `allowusers <admin>`, and the names of the other users that log in through SSH.

2. If the line is not there, do step 4 of chapter 01.

[↑ Back to TOC](#table-of-contents)

### Mail

Rule: `has_nonlocal_mta`.

A mail service must accept connections only on the loopback interface.

1. Show the programs that accept connections on port 25:

   ```bash
   ss -tlpn | grep ':25 '
   ```

   Result: no line, or lines with `127.0.0.1:25` and `[::1]:25` only.

2. If Postfix accepts connections on a different address, set it to loopback:

   ```bash
   postconf -e 'inet_interfaces = loopback-only'
   systemctl restart postfix
   ```

3. Do step 1 again.

For a different mail service, read its documentation. Chapter 01, [step 7](01-immediate-steps.md#7-services-that-are-not-necessary), has the same procedure.

[↑ Back to TOC](#table-of-contents)

### PAM on version 10

Rule: `accounts_password_pam_unix_enabled`. The rule wants the module `pam_unix` in the PAM configuration. On Rocky Linux 10, RHEL 10 and AlmaLinux 10, `authselect` controls the PAM configuration.

1. Show the profile of `authselect`, and make sure that the files agree with it:

   ```bash
   authselect current
   authselect check
   ```

   Result: `Current configuration is valid.`

2. If `authselect check` shows a problem, write the files again from the profile:

   ```bash
   authselect apply-changes -b
   ```

   The option `-b` makes a backup of the old files.

3. Show the module in the files:

   ```bash
   grep -n pam_unix /etc/pam.d/system-auth /etc/pam.d/password-auth
   ```

**WARNING:** Keep a second session as `root` open while you change PAM. An error in PAM can stop all logins, also `sudo`.

[↑ Back to TOC](#table-of-contents)

### Log service on the RHEL family

Rule: `ensure_journald_and_rsyslog_not_active_together`.

The rule wants only one log service: the journal or `rsyslog`. The journal always operates. Thus the rule fails if `rsyslog` is active. Many provider images of the RHEL family have `rsyslog` active.

1. Show the state of `rsyslog`:

   ```bash
   systemctl is-active rsyslog
   ```

   Result: `active` or `inactive`. If the result is `inactive`, the rule passes.

2. The standard of this guide is option A, on each server of the RHEL family:

   | Option | What you do | Effect |
   |--------|-------------|--------|
   | A: journal only (the standard) | Stop `rsyslog`. | The rule passes. No new lines go to `/var/log/messages` and `/var/log/secure`. |
   | B: journal and `rsyslog` | Keep `rsyslog`. | The rule fails. Write it in the list of [Known failures](#known-failures). Use option B only if a program must read `/var/log/messages` or `/var/log/secure`. |

   Step 10 of `server/immediate.sh` does option A: it stops and disables `rsyslog` when the journal is persistent. The package stays installed. Thus the rules `rsyslog_files_*` and `rsyslog_filecreatemode` still examine the files of `rsyslog`, and they pass.

For option A, do these steps (or run `server/immediate.sh --apply --only 10`):

1. Make sure that the journal is persistent, as in [step 10](01-immediate-steps.md#journal) of chapter 01:

   ```bash
   journalctl --disk-usage
   ls -d /var/log/journal
   ```

   Result: the size of the journal and the directory `/var/log/journal`.

2. Make sure that no program reads `/var/log/messages` or `/var/log/secure`. fail2ban of chapter 01 uses `backend = systemd`. It reads the journal.
3. Stop `rsyslog`:

   ```bash
   systemctl disable --now rsyslog
   ```

4. Scan again. Make sure of option A on a test VPS first.

[↑ Back to TOC](#table-of-contents)

### Known failures

Some rules fail on a VPS, and you cannot correct them. Keep these rules selected. Then the report shows them each month, and you see a change.
Write a list of these rules in the file `/root/hardening/known-failures.txt`. Write the date, the rule ID and the reason for each line.

| Rule | Reason |
|------|--------|
| `ensure_redhat_gpgkey_installed` | Rocky Linux only. The datastream `ssg-rl10-ds.xml` (0.1.83) looks for the GPG keys of Red Hat. A Rocky Linux server has the keys of Rocky Linux. The rule fails on each Rocky Linux 10 server. Do not install the keys of Red Hat. Examine by hand, see below. |
| `partition_for_tmp`, `partition_for_dev_shm` | Only if the rule fails. The VPS has one disk. Chapter 01 mounts `tmpfs` with the options. A separate mount can be sufficient for the rule. A test in a container cannot show the result. Write the rule in the list only after a scan on the real server shows `fail`. |
| Version 10: `no_files_or_dirs_unowned_by_user`, `no_files_or_dirs_ungroupowned`. Version 9: `no_files_unowned_by_user`, `file_permissions_ungroupowned` | Only files in the container storage of rootless Podman. See [chapter 04](04-podman-stack.md#files-in-the-container-storage). |
| `ensure_journald_and_rsyslog_not_active_together` | Only if you selected option B of [Log service on the RHEL family](#log-service-on-the-rhel-family). The standard is option A. |
| `set_ufw_default_rule` | Ubuntu only. Only if it fails because of `allow (outgoing)`. See [ufw as the firewall](#ufw-as-the-firewall). |

Examine `ensure_redhat_gpgkey_installed` by hand on Rocky Linux 10:

```bash
rpm -q gpg-pubkey --qf '%{VERSION}-%{RELEASE} %{SUMMARY}\n'
grep -H '^gpgcheck' /etc/yum.repos.d/*.repo
```

Result: only keys with the summary `Release Engineering (Rocky Linux 10)`, and `gpgcheck=1` in each file. A key of a different source is a problem: find where it came from.

Example of the file on Rocky Linux 10:

```text
2026-12-17 14:05:09  ensure_redhat_gpgkey_installed  Rocky Linux. ssg-rl10-ds.xml 0.1.83 looks for the Red Hat keys. Only Rocky Linux 10 keys are installed, gpgcheck=1.
```

Compare the report of each scan with this list. A failed rule that is not in the list is a new problem.

[↑ Back to TOC](#table-of-contents)

## Firewall, time and log service on Ubuntu

The Ubuntu content has rules for each firewall, each time service and each log service. Platform conditions select the rules for the services on the server.
The tailoring sets the firewall to `ufw`. The profile sets the time service to `systemd-timesyncd` and installs `rsyslog`.

**WARNING:** Do not apply the remediation on Ubuntu without the line `var_network_filtering_service=ufw`. Without it, the profile uses `nftables`, and the fix of `package_ufw_removed` removes `ufw`. The firewall of chapter 01 is then gone.

[↑ Back to TOC](#table-of-contents)

### ufw as the firewall

With the value `ufw`, the fix script does these changes:

- It installs `ufw`, enables the unit `ufw`, and runs `ufw --force enable` (`check_ufw_active`).
- It adds the rules for the loopback interface (`set_ufw_loopback_traffic`).
- It stops and masks the unit `nftables.service` (`service_nftables_disabled`). `ufw` does not use this unit.
- It does not remove `ufw` (`package_ufw_removed` does nothing with the value `ufw`).

The rules `nftables_ensure_default_deny_policy`, `iptables_rules_for_open_ports`, `ip6tables_rules_for_open_ports`, `set_iptables_default_rule` and `set_ip6tables_default_rule` apply only if `ufw` is not installed. With the tailoring, their result is `notapplicable`.

These rules have no automatic fix. Examine them by hand.

| Rule | Examine | Correct |
|------|---------|---------|
| `firewall_single_service_active` | `systemctl is-active ufw nftables iptables` | Only `ufw` must be `active`. Stop the others: `systemctl disable --now <unit>`. |
| `set_ufw_default_rule` | `ufw status verbose` | The line `Default:` must show `deny (incoming)`. |
| `ufw_rules_for_open_ports` | Compare `ss -tulpn` with `ufw status`. | Each port on an address that is not loopback must have a rule `allow` or `deny`. Add the rule, or set the service to `127.0.0.1`. For an `allow` rule, also add the port to `tailoring/firewall.allow`. Else step 6 of `server/immediate.sh` removes the rule. It keeps `deny` rules. |

Chapter 01 sets `ufw default allow outgoing`. If `set_ufw_default_rule` fails because of the outgoing policy, decide:

- Keep `allow (outgoing)` and write the rule in the list of [Known failures](#known-failures). Updates, DNS, time and backups then operate without more rules.
- Or set `ufw default deny outgoing`, and add an `allow out` rule for each connection that the server makes. Make sure of this on a test VPS first.

The result of the outgoing policy was not tested with a scan.

Step 6 of `server/immediate.sh` keeps the loopback rules of `set_ufw_loopback_traffic` and the `allow out` rules. It removes each other incoming `allow` rule that is not SSH and not in `tailoring/firewall.allow` (see [chapter 01, step 6](01-immediate-steps.md#only-ssh-and-the-listed-ports)).

For the ports of a rootless Podman stack, see [chapter 04](04-podman-stack.md#5-firewall-and-published-ports).

After the remediation, make sure that the firewall operates:

```bash
ufw status verbose
systemctl is-active ufw
```

Result: `Status: active`, the rule for your SSH port, and `active`.
If you use fail2ban of chapter 01, also run `fail2ban-client status sshd`. Result: the jail shows no error.

If the report shows the result `notchecked` for a rule of `ufw`, examine the rule with the commands of the table.

[↑ Back to TOC](#table-of-contents)

### Time service

The profile sets `var_timesync_service` to `systemd-timesyncd`. Chapter 01 uses `systemd-timesyncd` on Ubuntu 24.04. Thus no tailoring is necessary.
The fix script does these changes:

- `service_timesyncd_configured` puts `#` before each line `NTP=` and `FallbackNTP=` in `/etc/systemd/timesyncd.conf` and in the drop-in files. Then it writes `/etc/systemd/timesyncd.conf.d/oscap-remedy.conf` with `NTP=0.ubuntu.pool.ntp.org 1.ubuntu.pool.ntp.org` and `FallbackNTP=2.ubuntu.pool.ntp.org 3.ubuntu.pool.ntp.org`.
- `service_chronyd_disabled` stops and masks `chrony.service` if `chrony` is installed.

The rule `ntp_single_service_active` has no automatic fix. It wants exactly one of `chrony` and `systemd-timesyncd`.

1. Show the state of the time services:

   ```bash
   systemctl is-active systemd-timesyncd chrony
   timedatectl show -p NTPSynchronized
   ```

   Result: `active` for `systemd-timesyncd`, `inactive` for `chrony`, and `NTPSynchronized=yes`.

2. If both are `active`, stop `chrony`:

   ```bash
   systemctl disable --now chrony
   ```

If your provider gives a time server, the fix removes it from the configuration. To keep it, add a value line to `tailoring/ubuntu.values`. The first two servers become `NTP=`, the others `FallbackNTP=`:

```text
var_multiple_time_servers=<time-server-1>,<time-server-2>,0.ubuntu.pool.ntp.org,1.ubuntu.pool.ntp.org   # The time server of the provider first.
```

[↑ Back to TOC](#table-of-contents)

### Log service

With `rsyslog` active, the Ubuntu profile uses the rules for `rsyslog`. The fixes of `package_rsyslog_installed` and `service_rsyslog_enabled` install and start `rsyslog`.
The rules `journald_storage`, `journald_compress` and `journald_disable_forward_to_syslog` apply only while `rsyslog` is not active. Thus the two sets of rules do not conflict.

The fix of `journald_forward_to_syslog` sets `ForwardToSyslog=yes` in each journald file with a section `[Journal]`. This includes `/etc/systemd/journald.conf.d/10-hardening.conf` of chapter 01. The other lines of that file stay.

The rule `logging_services_active` has no automatic fix. It wants at least one active log service.

1. Show the state of the log services:

   ```bash
   systemctl is-active rsyslog systemd-journald
   grep -rn ForwardToSyslog /etc/systemd/journald.conf /etc/systemd/journald.conf.d/
   ```

   Result: two lines `active`, and `ForwardToSyslog=yes`.

2. If `rsyslog` is not active, start it:

   ```bash
   systemctl enable --now rsyslog
   ```

The log lines are now in the journal and in `/var/log/syslog`. This uses more disk space. See [Log size](#log-size).

[↑ Back to TOC](#table-of-contents)

## Rules that you must not add

Other profiles have rules that stop a function of this guide. Do not add them to the tailoring, and do not use these profiles without a new tailoring.

| Item | Profiles in the content 0.1.82 | Reason |
|------|-------------------------------|--------|
| `user.max_user_namespaces = 0` (`sysctl_user_max_user_namespaces`) | `cui` and `ospp` of AlmaLinux 9 | Rootless Podman uses user namespaces. With the value `0`, rootless Podman does not operate. See [chapter 04](04-podman-stack.md#user-namespaces). |
| Separate partitions for `/var`, `/var/log`, `/var/log/audit` and `/home` (`partition_for_var`, `partition_for_var_log`, `partition_for_var_log_audit`, `partition_for_home`) | `cis` (Level 2), `cis_workstation_l2`, `stig` and `anssi` of the RHEL family; `cis_level2_server` and `cis_level2_workstation` of Ubuntu | A VPS has one disk. A script cannot make these partitions. |
| Boot loader password (`grub2_password`, `grub2_uefi_password`) | Most profiles | See [Boot loader password](#boot-loader-password). |

The CIS Level 1 Server profile does not set `user.max_user_namespaces`, and no rule of it disables user namespaces.
The profile keeps IP forwarding off. Rootless Podman with `pasta` or `slirp4netns` does not use IP forwarding. See [chapter 04](04-podman-stack.md#ip-forward).

[↑ Back to TOC](#table-of-contents)

## Add your own tailoring line

You can remove a rule or change a value for your server. Each line in the files of `tailoring/` is a decision. Write the reason on the same line.

The format of the files:

| File | Format of a line | Example |
|------|------------------|---------|
| `tailoring/<family>.unselect` | One rule ID, without the prefix `xccdf_org.ssgproject.content_rule_`. | `grub2_password   # The reason.` |
| `tailoring/<family>.values` | `name=value`, without the prefix `xccdf_org.ssgproject.content_value_`. | `var_accounts_tmout=1800   # 30 minutes, because <reason>.` |

- `<family>` is `rhel` or `ubuntu`.
- The text after `#` is a comment. The scripts ignore it, and they ignore empty lines.
- The scripts remove all spaces from a line. Thus a value cannot contain a space or `#`.
- A rule ID can contain only letters, digits, `_`, `.` and `-`. Other characters stop the script with an error.

**CAUTION:** Each rule that you remove decreases the protection of the server. Write the reason, the risk and the compensating control in the comment.

1. Find the exact ID of the rule or the variable in the report or in the fix script.
2. Add the line to the correct file.
3. Make the tailoring file again:

   ```bash
   sudo ./server/scan.sh --tailor-only
   ```

   Result: a line `Wrote /root/hardening/tailoring.xml. Rules not selected: N. Values set: N. Skipped: N.` and the line `Tailored profile ID:`.

4. Read the `SKIP` lines. A line `SKIP rule <id>: it is not in the datastream of this OS version.` shows an ID that this OS version does not have.
   The file of the RHEL family is for versions 9 and 10. Thus a rule of one version gives a `SKIP` line on the other version. This is correct.
   If the ID must exist on this OS, look for a typing error. See [The script shows SKIP lines](02-openscap-cis-l1.md#the-script-shows-skip-lines) of chapter 02.
5. Write a new fix script and read it, as in [step 5](02-openscap-cis-l1.md#5-make-the-fix-script-and-read-it) of chapter 02:

   ```bash
   sudo ./server/remediate.sh
   ```

6. Scan again:

   ```bash
   sudo ./server/scan.sh
   ```

   Result: a removed rule is not in the report. A changed value shows in the report of its rule.

Put the changed files of `tailoring/` in the backup. They are the record of your decisions.

[↑ Back to TOC](#table-of-contents)

## Recovery

Use these procedures if you cannot log in or the server does not start after the remediation. Make a snapshot before each remediation. See [step 6](02-openscap-cis-l1.md#6-apply-the-remediation) of chapter 02.

[↑ Back to TOC](#table-of-contents)

### Console of the provider

The console of the provider shows the screen of the VPS in the web browser. It does not use SSH. Thus `AllowUsers`, `PermitRootLogin no` and the firewall do not stop it.

1. Log in to the account at the provider.
2. Open the console of the VPS. The provider can call it "VNC console", "serial console" or "web console".
3. Log in as `root` with the root password.

   Result: a shell as `root`. `pam_faillock` does not lock `root`.

4. Do the work fast. The shell timeout of 15 minutes also applies to the console.

On Ubuntu 24.04, `sshd -t` can show `Missing privilege separation directory: /run/sshd` in the console. Then run `mkdir -p /run/sshd` and test again.

[↑ Back to TOC](#table-of-contents)

### SSH does not let you log in

Start on your computer. Show the full output of the client:

```bash
ssh -v <admin>@<server>
```

| Message of the client | Cause | What you do |
|-----------------------|-------|-------------|
| `Permission denied (publickey)` | The user is not in `AllowUsers`, or the server does not have the key. | In the console: `sshd -T \| grep -i allowusers` and `cat /home/<admin>/.ssh/authorized_keys`. |
| `Too many authentication failures` | The SSH agent tried more keys than `MaxAuthTries 4`. | `ssh -o IdentitiesOnly=yes -i <key> <admin>@<server>` |
| `no matching cipher found`, `no matching key exchange method found` or `no matching MAC found` | The strong algorithms of the Ubuntu profile. The client is too old. | Update the SSH client. |
| The connection stops with a timeout. | The firewall does not allow the SSH port. | In the console, see the commands below the table. |
| `Connection refused` | `sshd` does not operate, or it uses a different port. | In the console: `sshd -t`, then `systemctl status sshd` (RHEL family) or `systemctl status ssh` (Ubuntu). |

Allow the SSH port in the console.

RHEL family:

```bash
firewall-cmd --permanent --add-service=ssh
firewall-cmd --reload
```

Ubuntu:

```bash
ufw allow OpenSSH
```

If you use a different SSH port, allow that port. See [step 6](01-immediate-steps.md#6-firewall) of chapter 01.
If fail2ban blocks your address, run `fail2ban-client set sshd unbanip <address>`.

[↑ Back to TOC](#table-of-contents)

### Undo an SSH drop-in file

The fix script writes the SSH settings to `/etc/ssh/sshd_config.d/00-complianceascode-hardening.conf` and `01-complianceascode-reinforce-os-defaults.conf`.
Before it writes a setting, each fix removes the lines of that setting from `/etc/ssh/sshd_config` and from all files in `/etc/ssh/sshd_config.d/`.
Thus the lines `PermitRootLogin` and `MaxAuthTries` go from `01-hardening.conf` of chapter 01 to `00-complianceascode-hardening.conf`. The values stay the same. `AllowUsers`, `PasswordAuthentication` and `KbdInteractiveAuthentication` stay in `01-hardening.conf`.

**WARNING:** Do not delete the file `00-complianceascode-hardening.conf`. It also contains `PermitRootLogin no` and `MaxAuthTries 4`. Without it, `sshd` uses its defaults for these settings. Change only the line that causes the problem.

1. Show the value that `sshd` uses:

   ```bash
   sshd -T | grep -i '^<keyword>'
   ```

2. Find the file and the line:

   ```bash
   grep -n -i '^<keyword>' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf
   ```

3. Copy the file to `/root/hardening`:

   ```bash
   cp -a /etc/ssh/sshd_config.d/00-complianceascode-hardening.conf "/root/hardening/00-complianceascode-hardening.conf.$(date -u +%Y-%m-%d_%H-%M-%S)"
   ```

4. Open the file with `vi`, and put `#` before the line.
5. If you must have a different value, write it in `/etc/ssh/sshd_config.d/01-hardening.conf`.
6. Test the configuration:

   ```bash
   sshd -t
   ```

   Result: no output and the exit code `0`.

7. Load the configuration: `systemctl reload sshd` (RHEL family) or `systemctl reload ssh` (Ubuntu).
8. On your computer, test a new login. Keep the open session until the new login operates.
9. Add the rule of the setting to `tailoring/<family>.unselect`, with the reason. Without this line, the next remediation writes the setting again.

[↑ Back to TOC](#table-of-contents)

### faillock locks a user

After too many wrong passwords, `pam_faillock` locks the account for 15 minutes. `sudo` and the console login then do not operate for this user.

1. Wait 15 minutes, or log in as `root` in the console.
2. Show the failed logins of the user:

   ```bash
   faillock --user <user>
   ```

   Result: one line for each failed login, with the time and the source.

3. Reset the counter:

   ```bash
   faillock --user <user> --reset
   ```

   Result: `faillock --user <user>` shows no failed logins.

4. If you do not know the source of the failed logins, read the journal: `journalctl _COMM=sudo --since '2026-11-12 08:00:00'`.

[↑ Back to TOC](#table-of-contents)

### The server does not start

An error in `/etc/fstab` stops the boot. The server then starts in emergency mode, and the console asks for the root password.

1. Open the console of the provider.
2. Type the root password at the prompt of the emergency mode.
3. Read the errors of the boot:

   ```bash
   journalctl -xb -p err --no-pager | tail -n 50
   ```

4. Test the file `/etc/fstab`:

   ```bash
   findmnt --verify
   ```

5. Correct the line with `vi /etc/fstab`. Put `#` before a line that you do not know.
6. Load the changed file and test it again:

   ```bash
   systemctl daemon-reload
   findmnt --verify
   ```

   Result: `0 parse errors, 0 errors`.

7. Reboot:

   ```bash
   systemctl reboot
   ```

If the server does not go to emergency mode, start it in rescue mode:

1. Restart the server from the panel of the provider, and open the console immediately.
2. In the GRUB menu, push `e` on the first entry.
3. Go to the line that starts with `linux`. Add `systemd.unit=rescue.target` at the end of the line.
4. Push `Ctrl+X` to start.

   Result: the console asks for the root password. Then do steps 3 to 7.

If the GRUB menu does not show, or you do not know the root password, use the rescue system.

[↑ Back to TOC](#table-of-contents)

### Rescue system of the provider

Most providers can start the VPS from a rescue image. The disk of the server is then a second disk.

**CAUTION:** Write down each file that you change from the rescue system. The fix script and the tailoring do not know about these changes.

1. In the panel of the provider, start the rescue system. Log in with the password that the provider shows.
2. Show the disks and the partitions:

   ```bash
   lsblk -f
   ```

3. Mount the root partition of the server. If the partition is in LVM, run `vgchange -ay` first:

   ```bash
   mount /dev/<root-partition> /mnt
   ```

4. Correct the problem:

   | Problem | Correction |
   |---------|------------|
   | An error in `/etc/fstab` | `vi /mnt/etc/fstab` |
   | A wrong SSH setting | Edit the file in `/mnt/etc/ssh/sshd_config.d/`. See [Undo an SSH drop-in file](#undo-an-ssh-drop-in-file). |
   | The root password is not known | `chroot /mnt passwd root` |

5. RHEL family: tell SELinux to label the files again at the next boot:

   ```bash
   touch /mnt/.autorelabel
   ```

   The rescue system does not set SELinux labels. The relabel at the boot can continue for some minutes.

6. Remove the mount:

   ```bash
   umount /mnt
   ```

7. In the panel of the provider, stop the rescue system and start the server from its disk.

[↑ Back to TOC](#table-of-contents)

### Restore the snapshot

If you cannot correct the server, restore the snapshot from before the remediation.

**WARNING:** The restore deletes all changes after the snapshot, also the data of your applications. Copy the data first, from the rescue system if necessary.

1. In the panel of the provider, restore the snapshot.
2. Log in through SSH.
3. Read the fix of the rule that caused the problem in `/root/hardening/fix_<stamp>.sh`. A copy of the fix script is not on the restored server. Use your copy, or write the fix script again.
4. Add a tailoring line for the rule, with the reason. See [Add your own tailoring line](#add-your-own-tailoring-line).
5. Do steps 5 and 6 of [chapter 02](02-openscap-cis-l1.md#5-make-the-fix-script-and-read-it) again.

[↑ Back to TOC](#table-of-contents)

## Operation tasks

A hardened server does not stay correct without work. Do these tasks at regular intervals. Write the date and the result of each task.

[↑ Back to TOC](#table-of-contents)

### Schedule

| Interval | Task | Section |
|----------|------|---------|
| Each day | Look at the failed units. | [Failed units](#failed-units) |
| Each week | Look at the updates and the reboot. Read the AIDE report. Look at the log size and the disk space. | [Updates and reboots](#updates-and-reboots), [AIDE reports](#aide-reports), [Log size](#log-size), [Disk space alarm](#disk-space-alarm) |
| Each month | Read the report of the monthly scan. Compare it with the list of known failures. | [Monthly scan](02-openscap-cis-l1.md#monthly-scan-with-a-systemd-timer), [Known failures](#known-failures) |
| Each quarter | Do a restore test. Read the list of users in `AllowUsers` and in the admin group. | [Backups](#backups) |
| After each change | Scan again. | [Scan after each change](02-openscap-cis-l1.md#scan-after-each-change) |

[↑ Back to TOC](#table-of-contents)

### Updates and reboots

Chapter 01, [step 8](01-immediate-steps.md#8-automatic-security-updates), installs the security updates automatically: `dnf-automatic` on the RHEL family and `unattended-upgrades` on Ubuntu. A new kernel operates only after a reboot.

1. Make sure that the updates operate.

   RHEL family:

   ```bash
   systemctl list-timers dnf-automatic.timer
   journalctl -u dnf-automatic.service -n 20 --no-pager
   ```

   Ubuntu:

   ```bash
   systemctl list-timers apt-daily-upgrade.timer
   tail -n 20 /var/log/unattended-upgrades/unattended-upgrades.log
   ```

2. Find out if a reboot is necessary.

   RHEL family:

   ```bash
   needs-restarting -r
   ```

   Ubuntu:

   ```bash
   ls /var/run/reboot-required
   ```

3. If a reboot is necessary, make a snapshot, and then reboot at a time with little load:

   ```bash
   systemctl reboot
   ```

4. After the reboot, log in and look at the failed units.

After an update, AIDE reports the changed files of the packages. See [AIDE reports](#aide-reports).

[↑ Back to TOC](#table-of-contents)

### Failed units

A unit in the state `failed` shows a problem: a service that stopped, a scan with failed rules, or a disk space alarm.

1. Show the failed units:

   ```bash
   systemctl --failed
   ```

   Result: `0 loaded units listed.` if there is no problem.

2. For each unit in the list, read its journal:

   ```bash
   journalctl -u <unit> -n 50 --no-pager
   ```

3. Correct the cause.
4. Set the state of the unit back:

   ```bash
   systemctl reset-failed <unit>
   ```

The monthly scan of chapter 02 puts `cis-scan.service` in the state `failed` if a rule fails. Read the report, and then run `systemctl reset-failed cis-scan.service`.

[↑ Back to TOC](#table-of-contents)

### Log size

Chapter 01, [step 10](01-immediate-steps.md#journal), sets the limit of the journal to 500 MB. Other log files have no limit of their own.

1. Show the size of the journal and of `/var/log`:

   ```bash
   journalctl --disk-usage
   du -sh /var/log
   du -sh /var/log/* | sort -h | tail -n 10
   ```

2. Find out if a file of `logrotate` rotates `/var/log/sudo.log`:

   ```bash
   grep -rl 'sudo.log' /etc/logrotate.conf /etc/logrotate.d/
   ```

3. If no file names `/var/log/sudo.log`, write this file:

   ```bash
   cat > /etc/logrotate.d/sudo-log <<'EOF'
   /var/log/sudo.log {
       monthly
       rotate 12
       compress
       missingok
       notifempty
   }
   EOF
   ```

4. Test the file:

   ```bash
   logrotate --debug /etc/logrotate.d/sudo-log
   ```

   Result: no error. The command shows the steps, but it does not rotate the file.

On Ubuntu, `rsyslog` also writes the log lines to `/var/log/syslog` and `/var/log/auth.log`. The package `rsyslog` rotates these files.
For the journal of a Podman stack, see [chapter 04](04-podman-stack.md#journal).

[↑ Back to TOC](#table-of-contents)

### Disk space alarm

A full disk stops the journal, the databases and the updates. A systemd timer can examine the disk space each hour. If a file system is more than 80 % full, the unit goes to the state `failed`, and `systemctl --failed` shows it.

1. Write the script:

   ```bash
   cat > /usr/local/sbin/disk-space-alarm <<'EOF'
   #!/bin/bash
   # Exit code 1 if a local file system is more than 80 % full.
   df --local --output=pcent,target -x tmpfs -x devtmpfs -x squashfs \
     | awk -v limit=80 'NR > 1 && $1 + 0 > limit {print "FULL: " $0; bad = 1} END {exit bad}'
   EOF
   chmod 0700 /usr/local/sbin/disk-space-alarm
   ```

   The option `-x squashfs` ignores the snap packages of Ubuntu. They are always 100 % full.

2. Write the service unit:

   ```bash
   cat > /etc/systemd/system/disk-space-alarm.service <<'EOF'
   [Unit]
   Description=Disk space alarm

   [Service]
   Type=oneshot
   ExecStart=/usr/local/sbin/disk-space-alarm
   EOF
   ```

3. Write the timer unit:

   ```bash
   cat > /etc/systemd/system/disk-space-alarm.timer <<'EOF'
   [Unit]
   Description=Hourly disk space alarm

   [Timer]
   OnCalendar=hourly
   Persistent=true

   [Install]
   WantedBy=timers.target
   EOF
   ```

4. Load the units and start the timer:

   ```bash
   systemctl daemon-reload
   systemctl enable --now disk-space-alarm.timer
   ```

5. Start the unit one time, as a test:

   ```bash
   systemctl start disk-space-alarm.service
   systemctl status disk-space-alarm.service --no-pager
   ```

   Result: the unit is `inactive (dead)` with the exit code `0`. If a file system is too full, the unit is `failed`, and the journal shows a line `FULL:`.

If you change the limit, change the value `80` in the script.
The tests for this guide ran the `df` and `awk` command in a container. The units were not tested on a VPS.

[↑ Back to TOC](#table-of-contents)

### AIDE reports

AIDE compares the files with its database. The profile adds a daily check. On the RHEL family, `aide_periodic_cron_checking` adds the line `05 4 * * * root /usr/sbin/aide --check` to `/etc/crontab`. On Ubuntu, `aide_periodic_checking_systemd_timer` starts the timer `dailyaidecheck.timer`.
cron sends the output of a job as mail to `root`. A server without a mail service cannot deliver this mail. Thus also run the check by hand each week.

1. Run the check.

   RHEL family:

   ```bash
   aide --check | less
   ```

   Ubuntu:

   ```bash
   aide --config /etc/aide/aide.conf --check | less
   ```

   Result: a list of the added, removed and changed files.

2. Compare the changed files with the updates and with your own changes. An update changes the files of its packages.
3. If a change has no known cause, do not update the database. Examine the server for an attack. Keep the report.
4. If all changes have a known cause, make the database again.

   RHEL family:

   ```bash
   aide --init
   mv /var/lib/aide/aide.db.new.gz /var/lib/aide/aide.db.gz
   ```

   Ubuntu:

   ```bash
   aideinit -y -f
   ```

For the files of a rootless Podman stack, see [chapter 04](04-podman-stack.md#aide).
The delivery of the AIDE report without a mail service was not tested.

[↑ Back to TOC](#table-of-contents)

### Backups

The hardening does not replace a backup. Use the backup of chapter 01, [step 12](01-immediate-steps.md#12-backups). For a Podman stack, also see [chapter 04](04-podman-stack.md#7-backups).

Also put these items in the backup:

- The files of `tailoring/`, and the list `/root/hardening/known-failures.txt`.
- The files that you changed by hand: `/etc/ssh/sshd_config.d/01-hardening.conf`, the firewall configuration, `/etc/logrotate.d/sudo-log` and the units of the disk space alarm.
- The journal `/var/log/journal`. The server sends no logs to a log server (see [Upload of the journal](#upload-of-the-journal)).

Do not put the reports and the ARF files of the scan in a backup that other persons can read. See [Keep the reports safe](02-openscap-cis-l1.md#keep-the-reports-safe).

[↑ Back to TOC](#table-of-contents)

## Next

If the server runs a rootless Podman stack, continue with [chapter 04: rootless Podman stack](04-podman-stack.md). Read it before the remediation of chapter 02.

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
