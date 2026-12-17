# Chapter 02: OpenSCAP and CIS Level 1

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

This chapter scans the server with OpenSCAP and the CIS Level 1 Server profile, and then corrects the rules that failed.
The work has eight steps: install, first scan, report, tailoring, fix script, remediation, second scan, and the regular scan.

Rules for this chapter:

- Do [chapter 01](01-immediate-steps.md) first. The remediation of this chapter can lock you out if chapter 01 is not complete.
- Run the commands on the server as `root`, unless the text says "on your computer". Log in as the admin user and run `sudo -i`.
- Run the scripts from the folder `guide_serverHarden`. See [Copy the files to the server](README.md#copy-the-files-to-the-server).
- "RHEL family" is Rocky Linux, RHEL and AlmaLinux, versions 9 and 10. The main targets of this guide are Rocky Linux 10 and RHEL 10.
- This chapter applies to the RHEL family and Ubuntu 24.04 LTS. Ubuntu 26.04 LTS and Fedora Linux have no CIS scan. See [Supported operating systems and content](#supported-operating-systems-and-content).
- Replace the values in `<...>` with your own values: `<admin>` is the name of the admin user, `<server>` is the address of the server, `<stamp>` is the time in a file name.
- The times in the file names are in UTC, in the format `yyyy-MM-dd_HH-mm-ss`.

## Table of Contents

- [What the tools are](#what-the-tools-are)
  - [OpenSCAP](#openscap)
  - [SCAP Security Guide](#scap-security-guide)
  - [CIS Level 1 Server](#cis-level-1-server)
- [Before you start](#before-you-start)
- [Supported operating systems and content](#supported-operating-systems-and-content)
- [1. Install the scanner](#1-install-the-scanner)
  - [Install with the script](#install-with-the-script)
  - [Install by hand: RHEL family](#install-by-hand-rhel-family)
  - [Install by hand: Ubuntu 24.04](#install-by-hand-ubuntu-2404)
- [2. First scan](#2-first-scan)
  - [Copy the report to your computer](#copy-the-report-to-your-computer)
- [3. Read the report](#3-read-the-report)
- [4. Tailoring](#4-tailoring)
- [5. Make the fix script and read it](#5-make-the-fix-script-and-read-it)
- [6. Apply the remediation](#6-apply-the-remediation)
- [7. Scan again](#7-scan-again)
- [8. Keep the server compliant](#8-keep-the-server-compliant)
  - [Scan after each change](#scan-after-each-change)
  - [Monthly scan with a systemd timer](#monthly-scan-with-a-systemd-timer)
  - [Keep the reports safe](#keep-the-reports-safe)
- [Alternative: Ansible](#alternative-ansible)
- [Troubleshooting](#troubleshooting)
  - [Warning about a remote file on AlmaLinux](#warning-about-a-remote-file-on-almalinux)
  - [Most rules have the result notapplicable](#most-rules-have-the-result-notapplicable)
  - [The scan stops or the server has no more memory](#the-scan-stops-or-the-server-has-no-more-memory)
  - [The download fails on Ubuntu 24.04](#the-download-fails-on-ubuntu-2404)
  - [The script shows SKIP lines](#the-script-shows-skip-lines)
  - [Undo the remediation](#undo-the-remediation)
- [Next](#next)

## What the tools are

### OpenSCAP

OpenSCAP is the scanner. Its command is `oscap`. The scanner reads a list of rules, examines the server for each rule, and writes a report.
The scanner can also write a fix script from the same rules.
The command `autotailor` of the same project makes a tailoring file. A tailoring file removes rules from a profile or changes their values.

[↑ Back to TOC](#table-of-contents)

### SCAP Security Guide

SCAP Security Guide (SSG) is the content: the rules, the checks and the fixes. The project ComplianceAsCode makes it.
One file, the datastream, contains all rules for one version of one operating system. The file name ends with `-ds.xml`.
A datastream has many profiles. A profile is a selection of rules with their values.
A rule has an ID that starts with `xccdf_org.ssgproject.content_rule_`. This guide writes only the last part of the ID, for example `sshd_disable_root_login`.

[↑ Back to TOC](#table-of-contents)

### CIS Level 1 Server

The Center for Internet Security (CIS) publishes a benchmark for each operating system. A benchmark is a list of recommendations.
Each recommendation has a level:

| Level | Purpose | Effect on the server |
|-------|---------|----------------------|
| Level 1 | A practical baseline. It decreases the attack surface with small effect on the function of the server. | Small. Chapter 03 gives the effects that you see in the daily work. |
| Level 2 | Defense in depth for environments where security is more important than ease of use. | Large. Level 2 can stop functions. For example, it adds many audit rules and it wants separate partitions. |

This guide uses Level 1 for servers. The profile of SSG is its implementation of that level.

Three limits are important:

- A scan is not a certification. A report with no failed rules does not prove that the server agrees with the CIS benchmark.
- SSG is not a product of CIS. Some recommendations of the benchmark have no automatic check in SSG.
- The scan shows the configuration of the operating system. It does not examine your application.

[↑ Back to TOC](#table-of-contents)

## Before you start

**WARNING:** Make a new snapshot of the server at the provider before you start. The remediation of step 6 changes many files. The snapshot is the only way back.

Make sure that all lines of this list are true:

- [Chapter 01](01-immediate-steps.md#result) is complete. `server/immediate.sh` shows no `FAIL`.
- The admin user logs in with an SSH key and can use `sudo`.
- The name of the admin user is in the line `AllowUsers` of `/etc/ssh/sshd_config.d/01-hardening.conf`.
- The console of the provider operates, and `root` has a password that you know. See [step 0](01-immediate-steps.md#0-before-you-start) and [step 2](01-immediate-steps.md#2-root-password-time-and-host-name) of chapter 01.
- The server has one of the operating systems of the table in the subsequent section.
- The server has 1 GB of free disk space in `/root`. One scan writes about 40 MB.
- You read [chapter 03](03-workable-server.md) before step 6.
- If the server runs a rootless Podman stack, you read [chapter 04](04-podman-stack.md) before step 6.

[↑ Back to TOC](#table-of-contents)

## Supported operating systems and content

| OS | Packages | Datastream (`DS`) | Profile ID (`PROFILE`) |
|----|----------|-------------------|------------------------|
| Rocky Linux 10 | `openscap-scanner`, `openscap-utils`, `scap-security-guide` (0.1.83) | `/usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_server_l1` |
| RHEL 10 | The same packages (0.1.83) | `/usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_server_l1` |
| Rocky Linux 9, RHEL 9 (not tested) | The same packages | `/usr/share/xml/scap/ssg/content/ssg-rl9-ds.xml`, `ssg-rhel9-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_server_l1` |
| AlmaLinux 9 | `openscap-scanner`, `openscap-utils`, `scap-security-guide` (0.1.82) | `/usr/share/xml/scap/ssg/content/ssg-almalinux9-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_server_l1` |
| AlmaLinux 10 | The same packages | `/usr/share/xml/scap/ssg/content/ssg-almalinux10-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_server_l1` |
| Ubuntu 24.04 LTS | `openscap-scanner`, `openscap-utils`, `curl`, `unzip`. The content comes from the upstream release v0.1.82. | `/root/hardening/ssg-ubuntu2404-ds.xml` | `xccdf_org.ssgproject.content_profile_cis_level1_server` |
| Ubuntu 26.04 LTS | None | None | None |
| Fedora Linux 44 and higher | None | None | None |

Notes:

- Ubuntu 24.04: the Ubuntu package `ssg-debderived` 0.1.71 has no content for 24.04. Thus `server/scan.sh` downloads the upstream release of ComplianceAsCode.
- Ubuntu 24.04: Canonical has its own tool, `usg` (Ubuntu Security Guide), for servers with an Ubuntu Pro subscription. This guide does not use it.
- Ubuntu 26.04: the release v0.1.82 has no CIS profile for 26.04. Do only the immediate steps of [chapter 01](01-immediate-steps.md) on such a server.
- Fedora Linux: this guide has no CIS scan for Fedora. The SCAP Security Guide has only a DRAFT CIS profile for Fedora, and the guide does not use it. Do only the immediate steps of [chapter 01](01-immediate-steps.md#fedora-linux).
- A rootless Podman stack with Quadlet `.pod` units, as in [chapter 04](04-podman-stack.md), must have Podman 5. Ubuntu 24.04 has Podman 4, thus such a stack is possible only on Ubuntu 25.04 or higher. Thus a server for a rootless Podman stack that must have the CIS scan must be in the RHEL family. Use Rocky Linux 10 or RHEL 10.
- The number of rules is different for each operating system: 324 rules on Rocky Linux 10 and RHEL 10 (version 0.1.83), 295 rules on AlmaLinux 9, 324 rules on AlmaLinux 10 and 408 rules on Ubuntu 24.04 (version 0.1.82). The tailoring of this guide removes two rules on Rocky Linux 10, RHEL 10 and AlmaLinux 10, one rule on AlmaLinux 9 and five rules on Ubuntu 24.04.

[↑ Back to TOC](#table-of-contents)

## 1. Install the scanner

### Install with the script

`server/scan.sh` installs the packages if they are missing. On Ubuntu 24.04, it also downloads the content. No separate install step is necessary.

To install the scanner and to make the tailoring file without a scan, run:

```bash
sudo ./server/scan.sh --tailor-only
```

Result: the packages are installed. The directory `/root/hardening` exists with the mode `0700`. The file `/root/hardening/tailoring.xml` exists.

[↑ Back to TOC](#table-of-contents)

### Install by hand: RHEL family

1. Install the packages:

   ```bash
   dnf -y install openscap-scanner openscap-utils scap-security-guide
   ```

2. Make the directory for the results:

   ```bash
   install -d -m 0700 /root/hardening
   ```

3. Set the variables for the manual commands of this chapter. Use the datastream of your operating system from the table:

   ```bash
   DS=/usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml
   PROFILE=xccdf_org.ssgproject.content_profile_cis_server_l1
   ```

4. Make sure that the datastream has the profile:

   ```bash
   rpm -q scap-security-guide
   oscap info --profiles "$DS" | grep cis_server_l1
   ```

   Result: the version of the package, and one line that starts with the profile ID.

[↑ Back to TOC](#table-of-contents)

### Install by hand: Ubuntu 24.04

1. Install the packages:

   ```bash
   apt-get update
   apt-get -y install openscap-scanner openscap-utils curl unzip
   ```

2. Make the directory for the results and go into it:

   ```bash
   install -d -m 0700 /root/hardening
   cd /root/hardening
   ```

3. Download the release:

   ```bash
   curl -fL --retry 3 -o scap-security-guide-0.1.82.zip \
     https://github.com/ComplianceAsCode/content/releases/download/v0.1.82/scap-security-guide-0.1.82.zip
   ```

   The file has a size of 183 MB.

4. Calculate the SHA-512 of the file:

   ```bash
   sha512sum scap-security-guide-0.1.82.zip
   ```

   Result: the value must be the same as `SSG_ZIP_SHA512` in the file `server/common.sh`. If the value is different, delete the file. Do not use it.

5. Get the datastream out of the file:

   ```bash
   unzip -j -o scap-security-guide-0.1.82.zip '*/ssg-ubuntu2404-ds.xml' -d /root/hardening
   rm scap-security-guide-0.1.82.zip
   ```

6. Set the variables for the manual commands of this chapter:

   ```bash
   DS=/root/hardening/ssg-ubuntu2404-ds.xml
   PROFILE=xccdf_org.ssgproject.content_profile_cis_level1_server
   ```

7. Make sure that the datastream has the profile:

   ```bash
   oscap info --profiles "$DS" | grep cis_level1_server
   ```

   Result: one line that starts with the profile ID.

[↑ Back to TOC](#table-of-contents)

## 2. First scan

The first scan uses the profile without changes. It shows where the server is now. It changes nothing on the server.

1. Start the scan:

   ```bash
   sudo ./server/scan.sh --no-tailoring
   ```

   The scan continues for some minutes. The time increases with the number of files on the disk.

   Result: the script shows the number of rules for each result. It writes two files with the mode `0600` and shows their paths:

   | File | Contents |
   |------|----------|
   | `/root/hardening/cis-l1_<stamp>.html` | The report for a person. Open it in a browser. |
   | `/root/hardening/cis-l1_<stamp>.arf.xml` | The full results for a program (ARF format). Its size is about 40 MB. |

2. Read the exit code of the script:

   | Exit code | Meaning |
   |-----------|---------|
   | `0` | No rule failed. |
   | `3` | One rule or more failed. This is the usual result of the first scan. |
   | `1` | An error occurred. Read the message of the script. |
   | `2` | The usage is not correct. |

The manual commands for the same scan are:

```bash
STAMP="$(date -u +%Y-%m-%d_%H-%M-%S)"
oscap xccdf eval --profile "$PROFILE" \
  --results-arf "/root/hardening/cis-l1_${STAMP}.arf.xml" \
  --report "/root/hardening/cis-l1_${STAMP}.html" \
  "$DS"
```

`oscap` uses a different exit code: `0` if no rule failed, `2` if one rule or more failed, `1` for an error.

[↑ Back to TOC](#table-of-contents)

### Copy the report to your computer

Only `root` can read the directory `/root/hardening`, and `root` cannot log in through SSH. Thus make a copy for the admin user first.

1. On the server, make a copy that the admin user owns:

   ```bash
   sudo install -o <admin> -g <admin> -m 0600 /root/hardening/cis-l1_<stamp>.html /home/<admin>/
   ```

2. On your computer, get the copy:

   ```bash
   scp <admin>@<server>:cis-l1_<stamp>.html .
   ```

3. On the server, delete the copy:

   ```bash
   rm /home/<admin>/cis-l1_<stamp>.html
   ```

4. On your computer, open the file `cis-l1_<stamp>.html` in a browser.

**CAUTION:** Do not publish the report. See [Keep the reports safe](#keep-the-reports-safe).

[↑ Back to TOC](#table-of-contents)

## 3. Read the report

The top of the report shows the profile, the time of the scan, the number of rules for each result, and a score.
The score is a count of the rules that passed. It is not a certification.

Each rule has one result:

| Result | Meaning | What you do |
|--------|---------|-------------|
| `pass` | The server agrees with the rule. | Nothing. |
| `fail` | The server does not agree with the rule. | Read the rule. Correct it in step 6, correct it by hand, or remove it with a tailoring. |
| `notapplicable` | The rule is not for this server. For example, the rule is for a package that is not installed, or for a mount point that does not exist. | Nothing. If most rules have this result, see [Troubleshooting](#most-rules-have-the-result-notapplicable). |
| `notchecked` | The content has no automatic check for the rule. | Read the rule and examine the server by hand. |
| `error` | The scanner could not complete the check. | Read the message in the report. Scan again. |
| `unknown` | The scanner could not get a result. | The same as for `error`. |
| `notselected` | The profile or the tailoring does not select the rule. | Nothing. The report does not show these rules by default. |
| `informational` | The rule gives information only. | Read it. |

Each rule also has a severity: `high`, `medium`, `low` or `unknown`. The severity comes from SSG, not from CIS.

To read the report:

1. Go to the section "Rule Overview".
2. Select only the result `fail` in the filter.
3. Start with the rules of the severity `high`.
4. Select the title of a rule.

   Result: the report shows the details of the rule: the description, the rationale, the items that the scanner found, and the remediation.

5. Read the remediation of the rule. It is a shell script and an Ansible snippet. If the rule has no remediation, a person must correct the rule by hand.
6. For each failed rule, make one decision:

   | Decision | When | Where |
   |----------|------|-------|
   | Correct it with the fix script. | The rule has a remediation and it does not stop a function of the server. | [Step 6](#6-apply-the-remediation) |
   | Correct it by hand. | The rule has no remediation. | [Rules that you correct by hand](03-workable-server.md#rules-that-you-correct-by-hand) |
   | Change its value. | The rule is correct but its value is too strict for the server. | [Step 4](#4-tailoring) |
   | Remove it. | The rule stops a function that the server must have. Write down the reason. | [Step 4](#4-tailoring) |

[↑ Back to TOC](#table-of-contents)

## 4. Tailoring

A tailoring changes the profile for your server. It does not change the datastream. The scanner reads the profile and the tailoring file together.
A tailoring can remove a rule from the profile, and it can change the value of a variable, for example a timeout.

The tailoring of this guide is in the folder `tailoring/`:

| File | Contents |
|------|----------|
| `tailoring/rhel.unselect` | The rules that the scan does not use on the RHEL family. One rule ID on each line. |
| `tailoring/ubuntu.unselect` | The rules that the scan does not use on Ubuntu. |
| `tailoring/rhel.values`, `tailoring/ubuntu.values` | The values that are different from the profile. One line `name=value` for each variable. |

Each line has its reason as a comment. [Chapter 03](03-workable-server.md) gives the reason, the risk and the compensating control for each change.

The tailoring of this guide has only these changes:

| Change | OS | Reason |
|--------|----|--------|
| Remove `grub2_password` | RHEL family, Ubuntu 24.04 | The VPS starts through the console of the provider. A boot loader password can stop a recovery from that console. |
| Remove `grub2_uefi_password` | Ubuntu 24.04 | The same reason, for a VPS that starts with UEFI. |
| Set `var_network_filtering_service=ufw` | Ubuntu 24.04 | Chapter 01 uses `ufw`. The profile selects `nftables`. |

The tailoring does not remove a rule only because it has no automatic fix. You correct those rules by hand.

**CAUTION:** Each rule that you remove decreases the protection of the server. Remove a rule only if you know the reason and the risk. Write the reason as a comment in the file.

1. Read [chapter 03](03-workable-server.md).
2. If your server must have a different tailoring, edit the files in `tailoring/`.
3. Make the tailoring file:

   ```bash
   sudo ./server/scan.sh --tailor-only
   ```

   Result: the file `/root/hardening/tailoring.xml` exists. The script shows the line `Tailored profile ID:` with the ID of the tailored profile.
   If a rule ID or a variable of a file is not in the datastream of this operating system, the script shows a `SKIP` line and continues.

4. Scan with the tailoring:

   ```bash
   sudo ./server/scan.sh
   ```

   Result: a new report. The rules that the tailoring removed are not in the list of failed rules.

The ID of the tailored profile is the profile ID and the text `_customized`:

| OS | Tailored profile ID |
|----|---------------------|
| RHEL family | `xccdf_org.ssgproject.content_profile_cis_server_l1_customized` |
| Ubuntu 24.04 | `xccdf_org.ssgproject.content_profile_cis_level1_server_customized` |

The scripts set this ID with the option `--new-profile-id` of `autotailor`. Without this option, the ID is different for each version of OpenSCAP.
For example, OpenSCAP 1.3.14 (AlmaLinux 9) adds `_customized`, but OpenSCAP 1.3.9 (Ubuntu 24.04) keeps the profile ID.
To see the ID, read it from the tailoring file:

```bash
grep -o 'Profile id="[^"]*"' /root/hardening/tailoring.xml
```

The manual commands for the same work are below. This example removes one rule and changes one value:

```bash
autotailor \
  --new-profile-id "${PROFILE}_customized" \
  --unselect grub2_password \
  --var-value var_accounts_tmout=900 \
  --output /root/hardening/tailoring.xml \
  "$DS" "$PROFILE"
chmod 0600 /root/hardening/tailoring.xml
TAILORED="$(grep -o 'Profile id="[^"]*"' /root/hardening/tailoring.xml | head -n 1 | cut -d'"' -f2)"
echo "$TAILORED"
STAMP="$(date -u +%Y-%m-%d_%H-%M-%S)"
oscap xccdf eval --profile "$TAILORED" \
  --tailoring-file /root/hardening/tailoring.xml \
  --results-arf "/root/hardening/cis-l1_${STAMP}.arf.xml" \
  --report "/root/hardening/cis-l1_${STAMP}.html" \
  "$DS"
```

[↑ Back to TOC](#table-of-contents)

## 5. Make the fix script and read it

The scanner can write one shell script with the fix of each rule of the profile. `server/remediate.sh` writes that script. Without `--apply`, it changes nothing on the server.

**WARNING:** Do not run a fix script that you did not read. The script runs as `root` and changes SSH, PAM, `sudo`, the firewall, the kernel parameters and the mounts. An incorrect change can lock you out.

1. Make the fix script:

   ```bash
   sudo ./server/remediate.sh
   ```

   Result: the script makes the tailoring file again and writes `/root/hardening/fix_<stamp>.sh` with the mode `0700`. Only `root` can read, change and run it.
   The script shows the path, the number of rules in the fix script and the number of rules without an automatic fix. The configuration of the server does not change.
   On Ubuntu 24.04, the script stops with an error if the fix script does not set `var_network_filtering_service` to `ufw`.

2. Show the number of fixes:

   ```bash
   grep -c '^# BEGIN fix' /root/hardening/fix_<stamp>.sh
   ```

   The fix of each rule is between a line `# BEGIN fix (<n> / <total>) for '<rule ID>'` and a line `# END fix for '<rule ID>'`.
   The script contains a fix for each rule of the profile, also for the rules that passed. A fix for a rule that passed changes nothing.

3. Show the rules that have no automatic fix:

   ```bash
   grep 'IS MISSING' /root/hardening/fix_<stamp>.sh
   ```

   Result: one line for each rule that a person must correct by hand. See [Rules that you correct by hand](03-workable-server.md#rules-that-you-correct-by-hand).

4. Search the script for the areas that can lock you out or stop a function:

   ```bash
   grep -n -E 'sshd|firewall|ufw|pam|sudoers|fstab|sysctl' /root/hardening/fix_<stamp>.sh | less
   ```

5. Read the fix of each line that you do not know. Open the script with `less` and search for the rule ID.

Look for these items:

| Search word | What the fix changes | What you make sure of |
|-------------|----------------------|-----------------------|
| `sshd` | The fix writes the files `/etc/ssh/sshd_config.d/00-complianceascode-hardening.conf` and `01-complianceascode-reinforce-os-defaults.conf`. They sort before `01-hardening.conf` of chapter 01. `sshd` uses the first value that it reads. The fix of `sshd_disable_root_login` writes `PermitRootLogin no`. | The admin user can log in with an SSH key. The fix does not write a line `AllowUsers`. The rule `sshd_limit_user_access` has no automatic fix. Your line of chapter 01 stays. |
| `firewall`, `ufw` | The fix starts the firewall and sets the rules for the loopback interface. | The firewall already has the rule for your SSH port. See [step 6](01-immediate-steps.md#6-firewall) of chapter 01. On Ubuntu 24.04, also make sure that the script has the line `var_network_filtering_service='ufw'`. See the warning of [step 6](#6-apply-the-remediation). |
| `pam` | The fix sets the password quality, the lock after failed logins (`pam_faillock`) and the group for `su`. On the RHEL family, it uses `authselect`. | You know the root password for the console. The admin user uses `sudo`, not `su`. |
| `sudoers` | The fix adds `Defaults use_pty`, a log file and a timeout for the password. It removes `!authenticate`. | The admin user has a password. A script that uses `sudo` without a terminal still operates only with a `NOPASSWD` rule. |
| `fstab` | The fix adds mount options to the mount points that exist in `/etc/fstab`. | `/tmp` and `/dev/shm` already have the options of [step 10](01-immediate-steps.md#mounts-for-tmp-and-devshm) of chapter 01. |
| `sysctl` | The fix writes kernel parameters to `/etc/sysctl.conf` and `/etc/sysctl.d/`. | No parameter stops a function of the server. The fix sets IP forwarding to `0`. For a rootless Podman stack, see [chapter 04](04-podman-stack.md#ip-forward). |

The manual command for the same fix script is:

```bash
STAMP="$(date -u +%Y-%m-%d_%H-%M-%S)"
oscap xccdf generate fix --profile "$TAILORED" \
  --tailoring-file /root/hardening/tailoring.xml \
  --fix-type bash \
  --output "/root/hardening/fix_${STAMP}.sh" \
  "$DS"
chmod 0700 "/root/hardening/fix_${STAMP}.sh"
```

[↑ Back to TOC](#table-of-contents)

## 6. Apply the remediation

**WARNING:** Make a snapshot of the server at the provider immediately before this step. The fix script has no undo. The snapshot is the only way back.

**WARNING:** Make sure that the console of the provider operates and that you know the root password. If SSH stops after this step, the console is the only access.

**WARNING:** Keep a second SSH session open during this step. Close it only after a new login operates.

**WARNING:** On Ubuntu 24.04, do not apply a remediation without the tailoring of this guide. The profile without changes selects `nftables` as the firewall. Its fix then removes the package `ufw`, and the firewall of chapter 01 is gone. The tailoring must set `var_network_filtering_service=ufw`. See [Firewall, time and log service on Ubuntu](03-workable-server.md#firewall-time-and-log-service-on-ubuntu).

**WARNING:** Do not apply the remediation on a server that already runs an application before you read [chapter 03](03-workable-server.md). On a server with a rootless Podman stack, also read [chapter 04](04-podman-stack.md).

1. Make sure that you did [step 5](#5-make-the-fix-script-and-read-it) for the tailoring that you use now.
2. Start the remediation:

   ```bash
   sudo ./server/remediate.sh --apply
   ```

   The script writes a new fix script, the same as in step 5. Then it examines the server. It stops with the exit code `1` and changes nothing in these conditions:

   | Condition | What you do |
   |-----------|-------------|
   | No user in the line `AllowUsers` has an SSH key and is in the group `wheel` (RHEL family) or `sudo` (Ubuntu). | Do [step 3](01-immediate-steps.md#3-admin-user-with-an-ssh-key) and [step 4](01-immediate-steps.md#4-ssh-daemon) of chapter 01. |
   | The firewall does not allow each SSH port. The fix script starts the firewall. | Do [step 6](01-immediate-steps.md#6-firewall) of chapter 01. |

3. Read the summary of the script.
4. Type the word `APPLY` and push Enter. All other input stops the script with the exit code `1`, and the script changes nothing.

   Result: the fix script runs. The output goes to the file `/root/hardening/fix_<stamp>.log`. The first database of AIDE can continue for some minutes.
   Then the script tests the SSH configuration with `sshd -t`. If the test passes, it reloads the SSH server. A new login then uses the new configuration. The sessions that are open stay open.
   The script shows the next steps.

   | Exit code of `remediate.sh` | Meaning |
   |-----------------------------|---------|
   | `0` | The fix script is written. With `--apply`: the fix script ran and `sshd -t` passed. |
   | `1` | An error occurred, a check stopped the script, the input was not `APPLY`, or `sshd -t` failed after the fix script. |
   | `2` | The usage is not correct. |

   The exit code of the fix script is in the last line of the log. It shows only the result of the last fix. Thus read the log.

5. Read the log for errors:

   ```bash
   grep -n -i -E 'error|fail|cannot' /root/hardening/fix_<stamp>.log | less
   ```

6. Test the SSH configuration:

   ```bash
   sshd -t
   ```

   Result: no output and the exit code `0`.

7. Test the file `/etc/fstab`:

   ```bash
   findmnt --verify
   ```

   Result: `0 parse errors, 0 errors`. Do not reboot with an error in `/etc/fstab`.

8. On your computer, in a new terminal, log in:

   ```bash
   ssh <admin>@<server>
   ```

   Result: the login operates. The server shows the banner of the profile before the login.

9. In the new session, make sure that `sudo` operates:

   ```bash
   sudo -v
   ```

   Result: `sudo` asks for the password of the admin user and shows no error.

10. Reboot the server. Some changes apply only after a reboot, for example the kernel modules and the boot parameters:

    ```bash
    systemctl reboot
    ```

11. On your computer, log in again:

    ```bash
    ssh <admin>@<server>
    ```

    Result: the login operates. If it does not, use the console. See [Recovery](03-workable-server.md#recovery).

[↑ Back to TOC](#table-of-contents)

## 7. Scan again

1. Scan with the tailoring:

   ```bash
   sudo ./server/scan.sh
   ```

2. Copy the new report to your computer. See [Copy the report to your computer](#copy-the-report-to-your-computer).
3. Compare the list of failed rules with the report of step 2.

Result: the remediation corrected most rules. Some rules still fail. This is the expected rest:

| Rest | Cause | What you do |
|------|-------|-------------|
| Rules without an automatic fix | The content has no fix. The line `IS MISSING` of step 5 shows them. | Correct them by hand. See [Rules that you correct by hand](03-workable-server.md#rules-that-you-correct-by-hand). |
| Rules for separate partitions | A script cannot make a partition on a disk that is in use. | Use the mounts of chapter 01 for `/tmp` and `/dev/shm`. |
| Rules that failed in the log | A fix stopped with an error. | Read `/root/hardening/fix_<stamp>.log`. Correct the cause. Do steps 5 and 6 again. |
| Rules about files of an application | The application made files after the remediation. | Read the rule. Correct the files or the application. |

When the result is good, make a new snapshot at the provider.
Keep the files of `tailoring/` that you used. They are the record of your decisions.

[↑ Back to TOC](#table-of-contents)

## 8. Keep the server compliant

A server does not stay compliant. Updates, new packages and manual changes can make rules fail again.

### Scan after each change

Scan again after each of these events:

- An update of the package `scap-security-guide` (RHEL family). A new version can add rules and change checks. To see the version, run `rpm -q scap-security-guide`.
- A new version of this guide with a different `SSG_VERSION` in `server/common.sh` (Ubuntu 24.04).
- A new service or a new package on the server.
- An upgrade of the operating system to a new minor version.
- A change of SSH, PAM, `sudo`, the firewall or the mounts.

```bash
sudo ./server/scan.sh
```

Do not apply a new fix script automatically. Do steps 5 and 6 again, with a snapshot, for each new remediation.

[↑ Back to TOC](#table-of-contents)

### Monthly scan with a systemd timer

A system timer starts the scan one time each month. `root` installs the timer, because the scan must run as `root`.
The units must use a copy of the guide folder that only `root` can change.

1. Copy the folder to `/root` and make `root` the owner:

   ```bash
   cp -a /home/<admin>/guide_serverHarden /root/
   chown -R root:root /root/guide_serverHarden
   ```

2. Write the service unit:

   ```bash
   cat > /etc/systemd/system/cis-scan.service <<'EOF'
   [Unit]
   Description=CIS Level 1 Server scan with OpenSCAP

   [Service]
   Type=oneshot
   ExecStart=/bin/bash /root/guide_serverHarden/server/scan.sh
   Nice=10
   IOSchedulingClass=idle
   EOF
   ```

3. Write the timer unit:

   ```bash
   cat > /etc/systemd/system/cis-scan.timer <<'EOF'
   [Unit]
   Description=Monthly CIS Level 1 Server scan

   [Timer]
   OnCalendar=monthly
   Persistent=true
   RandomizedDelaySec=1h

   [Install]
   WantedBy=timers.target
   EOF
   ```

4. Load the units and start the timer:

   ```bash
   systemctl daemon-reload
   systemctl enable --now cis-scan.timer
   ```

5. Make sure that the timer is active:

   ```bash
   systemctl list-timers cis-scan.timer
   ```

   Result: one line with the time of the next scan. `OnCalendar=monthly` is the first day of each month at 00:00:00 UTC, plus a random delay of up to one hour.

6. Start one scan now, as a test:

   ```bash
   systemctl start cis-scan.service
   journalctl -u cis-scan.service -n 30 --no-pager
   ```

   Result: the journal shows the counts of the results and the paths of the new report.

How to read the state of the unit:

| State of `cis-scan.service` | Cause | What you do |
|-----------------------------|-------|-------------|
| `inactive (dead)`, exit code `0` | No rule failed. | Nothing. |
| `failed`, exit code `3` | One rule or more failed. | Read the newest report in `/root/hardening`. |
| `failed`, exit code `1` | The scan had an error. | Read the journal: `journalctl -u cis-scan.service`. |

- `Persistent=true` starts a scan after the boot if the server was off at the planned time.
- `systemctl --failed` shows the unit in the state `failed`. Thus one command shows that a rule failed. Make this command a part of your regular work. See [Operation tasks](03-workable-server.md#operation-tasks).
- After you read the report, set the state of the unit back: `systemctl reset-failed cis-scan.service`.
- The timer scans only. It does not apply a remediation.
- After a new version of the guide, copy the folder to `/root` again (step 1).

[↑ Back to TOC](#table-of-contents)

### Keep the reports safe

A report and an ARF file show the full configuration of the server: the users, the packages, the open ports and each rule that failed. For an attacker, this is a list of the weak points.

- Keep the reports in `/root/hardening`. The scripts make the directory with the mode `0700`.
- Do not publish a report. Do not put a report into a git repo, an issue or a chat.
- Delete the copy in the home directory of the admin user after you copied it.
- Delete old results at regular intervals. Each scan writes about 40 MB. This command deletes the results that are older than 180 days:

  ```bash
  find /root/hardening -name 'cis-l1_*' -mtime +180 -delete
  ```

[↑ Back to TOC](#table-of-contents)

## Alternative: Ansible

If you control your servers with Ansible, the scanner can write a playbook in the place of a shell script. The playbook has the same fixes.
Run the playbook from your control computer, not on the server.

1. On the server, write the playbook:

   ```bash
   oscap xccdf generate fix --profile "$TAILORED" \
     --tailoring-file /root/hardening/tailoring.xml \
     --fix-type ansible \
     --output /root/hardening/cis-l1-playbook.yml \
     "$DS"
   ```

2. Copy the playbook to your control computer. Use the procedure of [Copy the report to your computer](#copy-the-report-to-your-computer).
3. Read the playbook. The warnings of [step 5](#5-make-the-fix-script-and-read-it) and [step 6](#6-apply-the-remediation) also apply to the playbook.
4. On the control computer, show the changes without a change of the server:

   ```bash
   ansible-playbook -i '<server>,' -u <admin> --become --ask-become-pass --check --diff cis-l1-playbook.yml
   ```

5. On the control computer, apply the playbook:

   ```bash
   ansible-playbook -i '<server>,' -u <admin> --become --ask-become-pass cis-l1-playbook.yml
   ```

6. Do [step 6](#6-apply-the-remediation) from the test of the SSH configuration, and then [step 7](#7-scan-again).

On the RHEL family, the package `scap-security-guide` also has a playbook for the profile without a tailoring: `/usr/share/scap-security-guide/ansible/almalinux9-playbook-cis_server_l1.yml` on AlmaLinux 9.
That playbook does not know your tailoring. Use the playbook of step 1.

[↑ Back to TOC](#table-of-contents)

## Troubleshooting

### Warning about a remote file on AlmaLinux

On AlmaLinux 9, the scanner shows these lines:

```text
WARNING: Datastream component 'scap_org.open-scap_cref_oval-org.almalinux.alsa-9.xml.bz2' points out to the remote 'https://security.almalinux.org/oval/org.almalinux.alsa-9.xml.bz2'. Use '--fetch-remote-resources' option to download it.
WARNING: Skipping 'https://security.almalinux.org/oval/org.almalinux.alsa-9.xml.bz2' file which is referenced from datastream
```

The remote file is the list of the security advisories of AlmaLinux. The scanner does not download it by default.
The warning does not change the results of the configuration rules. You can ignore it.
The automatic security updates of [step 8](01-immediate-steps.md#8-automatic-security-updates) of chapter 01 do the same work as the rule that uses this file.

[↑ Back to TOC](#table-of-contents)

### Most rules have the result notapplicable

There are two causes:

- The datastream is for a different version of the operating system. For example, the file `ssg-almalinux9-ds.xml` on an AlmaLinux 10 server.
- The scan runs in a container, not on a server.

1. Show the operating system:

   ```bash
   grep -E '^(ID|VERSION_ID)=' /etc/os-release
   ```

2. Show the datastream that the scan used. It is in the output of `server/scan.sh`. For a manual scan, it is the value of `DS`.
3. Make sure that the datastream agrees with the operating system. Use the table of [Supported operating systems and content](#supported-operating-systems-and-content).
4. Show the type of the machine:

   ```bash
   systemd-detect-virt
   ```

   Result: for example `kvm`. The result must not be `podman`, `docker`, `lxc` or `openvz`.

A scan in a container is not a scan of a server. A container has no kernel, no boot loader and no mounts of its own.
Thus the scanner gives `notapplicable` for most rules there. In a test for this guide, an AlmaLinux 9 container gave 219 of 294 rules as `notapplicable`.
The test `tests/test-content.sh` uses containers only to make sure that the scripts and the content operate. Its results say nothing about a server.

[↑ Back to TOC](#table-of-contents)

### The scan stops or the server has no more memory

The rules that examine all files on the disk use much memory and much time on a disk with many files.

- Make sure that the server has swap. See [step 10](01-immediate-steps.md#swap) of chapter 01.
- Start the scan at a time with little load.
- Read the kernel messages for a stopped process: `journalctl -k | grep -i 'out of memory'`.

[↑ Back to TOC](#table-of-contents)

### The download fails on Ubuntu 24.04

`server/scan.sh` downloads the release from `github.com`. If the server cannot connect to `github.com`, copy the file by hand.

1. On your computer, download the file `scap-security-guide-0.1.82.zip` from the URL of [Install by hand: Ubuntu 24.04](#install-by-hand-ubuntu-2404).
2. Copy the file to the server with `scp`.
3. On the server, move the file to `/root/hardening`:

   ```bash
   sudo install -d -m 0700 /root/hardening
   sudo mv /home/<admin>/scap-security-guide-0.1.82.zip /root/hardening/
   ```

4. Start the script again.

   Result: the script finds the file, compares its SHA-512, and does not download it again.

[↑ Back to TOC](#table-of-contents)

### The script shows SKIP lines

The tailoring files have rule IDs for all versions of an OS family. Some rules exist only in one version.
For a rule ID or a variable that the datastream of the server does not have, the script shows a `SKIP` line and continues. This is not an error.
If a `SKIP` line shows a rule that you added, make sure that the ID has no typing error:

```bash
oscap info --profile "$PROFILE" "$DS" | less
grep -c 'content_rule_<rule ID>"' "$DS"
```

Result of the second command: a number that is more than `0` if the rule exists.

[↑ Back to TOC](#table-of-contents)

### Undo the remediation

The fix script has no undo. The fixes change many files, and some fixes delete packages.

- To go back fully, restore the snapshot that you made before step 6.
- To go back for one rule, read the fix of that rule in `/root/hardening/fix_<stamp>.sh`. Then change the same file back by hand, and add the rule to the tailoring.
- If you cannot log in, see [Recovery](03-workable-server.md#recovery).

[↑ Back to TOC](#table-of-contents)

## Next

Continue with [chapter 03: a workable server](03-workable-server.md). If the server runs a rootless Podman stack, then read [chapter 04](04-podman-stack.md).

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
