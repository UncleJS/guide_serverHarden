# VPS hardening guide

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

A new VPS from a hosting provider is not safe on the first day.
This guide gives the steps that make the server safe before you put an application on it.
The guide has four chapters:

- the steps that you must do immediately,
- a scan and a remediation with OpenSCAP and the CIS Level 1 Server profile,
- the tailoring that keeps the server workable,
- the settings for a rootless Podman stack on the hardened server.

The guide is for an administrator with `root` access on a new VPS.
Run the commands of the guide on the VPS. Do not run them on a development computer.

## Table of Contents

- [Before you start](#before-you-start)
- [Order of work](#order-of-work)
- [Supported operating systems](#supported-operating-systems)
- [Copy the files to the server](#copy-the-files-to-the-server)
- [Scripts](#scripts)
  - [Exit codes](#exit-codes)
- [Scripts for developers](#scripts-for-developers)
- [Folder layout](#folder-layout)
- [What this guide does not cover](#what-this-guide-does-not-cover)
- [License](#license)

## Before you start

**WARNING:** Make a snapshot of the server at the provider before you start. A step of this guide can stop the server or lock you out. The snapshot is the only way back.

**WARNING:** Make sure that the console of the provider (VNC, serial or rescue) operates before you change SSH. The console is the only access to the server if SSH stops.

**WARNING:** Keep one `root` session open while you change SSH. Close it only after a new login operates.

**WARNING:** Do the chapters in order. Chapter 02 can lock you out if chapter 01 is not complete. The remediation of chapter 02 stops the `root` login through SSH. Without the admin user and the SSH key of chapter 01, you then have no access.

[↑ Back to TOC](#table-of-contents)

## Order of work

| Chapter | File | Contents |
|---------|------|----------|
| 01 | [01-immediate-steps.md](01-immediate-steps.md) | The steps that you must do immediately on a new server: updates, admin user, SSH, firewall, automatic security updates, SELinux or AppArmor, journal, swap, `/tmp` and `/dev/shm`, optional fail2ban, and backups. |
| 02 | [02-openscap-cis-l1.md](02-openscap-cis-l1.md) | The scan with OpenSCAP and the remediation with the CIS Level 1 Server profile. |
| 03 | [03-workable-server.md](03-workable-server.md) | The tailoring: the rules that you change or remove so that the server stays workable. |
| 04 | [04-podman-stack.md](04-podman-stack.md) | The settings for a server that runs a rootless Podman stack (containers in a pod, with Quadlet units). |

1. Do chapter 01 on each new server.
2. Read chapter 03 before you apply the remediation of chapter 02.
3. Do chapter 04 only on a server that runs a rootless Podman stack.

[↑ Back to TOC](#table-of-contents)

## Supported operating systems

| OS | `immediate.sh` | CIS Level 1 Server scan | SCAP content |
|----|----------------|-------------------------|--------------|
| **Rocky Linux 10 and RHEL 10 (main targets)** | Yes (tested in containers: `rockylinux:10.3` and UBI `ubi10/ubi:10.3`) | Yes (tested in containers) | Package `scap-security-guide` 0.1.83. Profile `xccdf_org.ssgproject.content_profile_cis_server_l1`. |
| Rocky Linux 9 and RHEL 9 | Yes (not tested) | Yes (not tested, same profile ID) | Package `scap-security-guide`. |
| AlmaLinux 9, 10 | Yes (tested in containers) | Yes | Package `scap-security-guide` 0.1.82. Profile `xccdf_org.ssgproject.content_profile_cis_server_l1`. |
| Ubuntu 24.04 LTS | Yes (tested in containers) | Yes | Upstream ComplianceAsCode release v0.1.82. The Ubuntu package `ssg-debderived` 0.1.71 has no content for 24.04. Profile `xccdf_org.ssgproject.content_profile_cis_level1_server`. |
| Ubuntu 26.04 LTS | Yes (tested in containers) | No. Release v0.1.82 has no CIS profile for 26.04. | None |
| Fedora Linux 44 and higher (Server and Workstation) | Yes (tested in containers on Fedora 44 and 45) | No. The SCAP Security Guide has only a DRAFT CIS profile for Fedora. The guide does not use it. | None |

A stack with Quadlet `.pod` units must have Podman 5. Ubuntu 24.04 LTS has Podman 4. Thus, on Ubuntu, such a stack operates only on Ubuntu 25.04 or higher.
Ubuntu 26.04 has no CIS content yet. Thus, on Ubuntu, a server for such a stack has no CIS scan until CIS content for 26.04 exists. Do only the immediate steps of chapter 01 on such a server.
If a server for such a stack must have the CIS scan, use Rocky Linux 10 or RHEL 10. See [chapter 04](04-podman-stack.md).

Fedora Linux has no CIS scan in this guide. On Fedora, do only the immediate steps of chapter 01. `scan.sh` and `remediate.sh` stop with the message "No CIS profile".
On Fedora Workstation, `immediate.sh` does not install or start an SSH server, and it does not disable the desktop services. See the Fedora notes in [chapter 01](01-immediate-steps.md#fedora-linux).

The server must be a full virtual machine (for example KVM). A VPS of the container type (OpenVZ, LXC) is not sufficient. See step 0 of [chapter 01](01-immediate-steps.md#0-before-you-start).

[↑ Back to TOC](#table-of-contents)

## Copy the files to the server

The scripts and the tailoring files must be on the server. Copy the full folder `guide_serverHarden` (the clone of this repo).

If the repo is private, `scp` from a computer that has a clone of the repo is the simple way.

1. On your computer, go to the folder that contains the clone `guide_serverHarden`.
2. Copy the folder to the home directory of your user on the server:

   ```bash
   scp -r guide_serverHarden <admin>@<server>:
   ```

   On a new server, only the user `root` exists. Then use `root` in the place of `<admin>`.

3. On the server, go to the folder:

   ```bash
   cd ~/guide_serverHarden
   ```

A `git clone` on the server is also possible:

```bash
git clone git@github.com:<owner>/guide_serverHarden.git
```

For a private repo, the server must then have a key or a token that can read the repo. Do not keep such a key on a server if it is not necessary.

After step 3 of chapter 01, the admin user owns the work. Copy the folder again as the admin user, or move it to the home directory of the admin user.

[↑ Back to TOC](#table-of-contents)

## Scripts

Run the scripts on the server as `root` (with `sudo`), from the folder `guide_serverHarden`. Each script shows its help with `-h` or `--help`.

| Script | Function |
|--------|----------|
| `server/immediate.sh [--apply] [--admin-user <name>] [--ssh-port <port>] [--only <n,n,...>] [-h\|--help]` | Examines steps 0 to 10 of chapter 01. Step 11 (fail2ban) runs only with `--only 11`. The script does not examine step 12 (backups). Without `--apply`, the script is in report mode: it changes nothing. For each step, it prints one line or more, `PASS\|WARN\|FAIL\|INFO  step <n>: <text>`. A `Fix:` line with the command or the manual work that corrects the items follows the `WARN` and `FAIL` items. With `--apply`, the script does each change that is necessary. It asks for a confirmation before each change and keeps a `.bak` copy of each file that it replaces or extends. Then it shows the report again. The script never reboots the server. If only a reboot applies a change, the script shows `done, a reboot is necessary`. Step 4 changes the SSH daemon only with `--admin-user`, only if that user has an SSH key, a password and sudo rights, and only if `/etc/ssh/sshd_config` has the line `Include /etc/ssh/sshd_config.d/*.conf`. `--only` limits the work to the given step numbers. For the checks and the fixes of each step, see [the reference of immediate.sh](docs/immediate-reference.md). |
| `server/scan.sh [--tailor-only] [--no-tailoring] [-h\|--help]` | Installs the scanner if it is missing. Makes `/root/hardening/tailoring.xml` from the files in `tailoring/`. Scans the server with the CIS Level 1 Server profile. Writes the report `/root/hardening/cis-l1_<yyyy-MM-dd_HH-mm-ss>.html` and the results `/root/hardening/cis-l1_<yyyy-MM-dd_HH-mm-ss>.arf.xml`. `--tailor-only` makes the tailoring file and does not scan. `--no-tailoring` scans with the profile without changes. |
| `server/remediate.sh [--apply] [-h\|--help]` | Writes the fix script `/root/hardening/fix_<stamp>.sh` (mode `0700`), so that you can read it first. Without `--apply`, the script changes nothing on the server. With `--apply`, the script refuses to continue if no admin user with an SSH key is in `AllowUsers`, if the firewall does not allow an SSH port, or (on Ubuntu) if the fix script does not keep ufw. Then you must type the word `APPLY`. Only then the fix script runs. The script writes the log `/root/hardening/fix_<stamp>.log`, runs `sshd -t` and reloads the SSH daemon. Then reboot the server and run `scan.sh` again. |
| `server/common.sh` | The shared values of the scripts. Do not run it directly. |

The scripts in `scripts/` and `tests/` are for developers. Do not run them on the server. See [Scripts for developers](#scripts-for-developers).

The scripts write their files to the directory `/root/hardening`. To use a different directory, set the environment variable `HARDEN_DIR`:

```bash
sudo HARDEN_DIR=/root/scan-results ./server/scan.sh
```

The times in the file names are in UTC, in the format `yyyy-MM-dd_HH-mm-ss`.

[↑ Back to TOC](#table-of-contents)

### Exit codes

| Script | Exit code | Meaning |
|--------|-----------|---------|
| `server/immediate.sh` | `0` | No item has the result `FAIL`. With `--apply`: no item has the result `FAIL` in the report after the changes, and no change failed. A reboot that is necessary does not change the exit code. |
| `server/immediate.sh` | `1` | One item or more has the result `FAIL`, or an error occurred. With `--apply`: also if one change or more failed. |
| `server/immediate.sh` | `2` | The usage is not correct. |
| `server/scan.sh` | `0` | No rule failed. |
| `server/scan.sh` | `3` | One rule or more failed. |
| `server/scan.sh` | `1` | An error occurred. |
| `server/scan.sh` | `2` | The usage is not correct. |
| `server/remediate.sh` | `0` | Without `--apply`: the fix script is written. With `--apply`: the fix script ran and `sshd -t` passed. |
| `server/remediate.sh` | `1` | An error occurred, the server has no CIS content, or the script refused to apply the fix script. See [Scripts](#scripts) for the reasons. |
| `server/remediate.sh` | `2` | The usage is not correct. |

The exit code of `remediate.sh --apply` does not show the result of each fix. Read the log `/root/hardening/fix_<stamp>.log`, then scan again.

[↑ Back to TOC](#table-of-contents)

## Scripts for developers

These scripts run on a development computer with rootless Podman. They are not for the server. They use only `podman` and `systemctl --user`. All the work occurs in containers. Each script shows its help with `-h` or `--help`.

| Script | Function | Exit codes |
|--------|----------|------------|
| `scripts/install.sh [--no-build]` | Examines the prerequisites: Podman is installed and rootless, the user is not `root`, the systemd user session operates. Then it calls `build.sh`. This repo has no Quadlet units, thus it installs none. | `0` complete, `1` a prerequisite is missing or the build failed, `2` usage |
| `scripts/build.sh [<os> ...]` | Builds the test images (all eight OS if you give no OS name). Then it removes the dangling images of this repo. | `0` complete, `1` the build failed, `2` usage |
| `scripts/lint.sh` | Runs shellcheck and markdownlint-cli2 in a `podman build` of `lint/Containerfile`. Then it removes the lint image. | `0` all checks passed, `1` a check failed, `2` usage |
| `scripts/start.sh`, `scripts/stop.sh` | This repo has no service and no pod. The scripts tell you this. | `0`, `2` usage |
| `scripts/restart.sh` | Calls `stop.sh`, then `start.sh`. | `0`, `2` usage |
| `scripts/uninstall.sh [--purge] [--remove-quadlets]` | Removes the containers, the images that this repo built, the dangling images of this repo, and the pulled images of this repo (it keeps an image that a different container uses, and tells you). At the end, it examines Podman and the unit directory for leftovers. `--purge` also removes volumes, and `--remove-quadlets` also removes Quadlet units. This repo makes no volumes and no units. | `0` no leftovers, `1` leftovers found (it prints them), `2` usage |
| `tests/test-content.sh [--keep] [<os> ...]` | For each OS (`rocky10`, `rhel10`, `alma9`, `alma10`, `ubuntu2404`, `ubuntu2604`, `fedora44`, `fedora45`; all eight if you give no OS name), it builds a test image and runs the server scripts in a container: `immediate.sh` in report mode, `scan.sh --tailor-only`, `scan.sh` and `remediate.sh` without `--apply`. It makes sure that the scripts do not change `/etc`. It prints `PASS` or `FAIL` for each OS and step. It removes its containers and images at the end, but not with `--keep`. | `0` all passed, `1` a test failed, `2` usage |
| `tests/in-container.sh [--no-cis]` | `test-content.sh` runs it in the test container. It does not run outside a container. | |

All images and containers of this repo have the label `io.unclejs.repo=guide_serverharden` and the name prefix `guide_serverharden_`. The pinned image tags are in `scripts/common.sh`.

A container test is not a CIS audit. In a container, OpenSCAP gives `notapplicable` for many rules. The test makes sure that the scripts and the SCAP content operate. It does not test a remediation on a real server.

[↑ Back to TOC](#table-of-contents)

## Folder layout

```text
guide_serverHarden/
├── README.md                  this file
├── 01-immediate-steps.md      chapter 01
├── 02-openscap-cis-l1.md      chapter 02
├── 03-workable-server.md      chapter 03
├── 04-podman-stack.md         chapter 04
├── server/                    the scripts that you run on the server
├── tailoring/                 the rules that the scan changes or removes, and firewall.allow
├── docs/                      the writing rules (ASD-STE100) and the reference of immediate.sh
├── scripts/                   the scripts for developers (Podman, not the server)
├── lint/                      the lint container for developers
└── tests/                     the tests for developers (containers, not the server)
```

| Folder | Contents |
|--------|----------|
| `server/` | `immediate.sh`, `scan.sh`, `remediate.sh` and `common.sh`. See [Scripts](#scripts). |
| `tailoring/` | The tailoring files. `server/scan.sh` makes `tailoring.xml` from them. [Chapter 03](03-workable-server.md) gives the reason for each change. Also `firewall.allow`: the ports that the firewall permits in addition to SSH (empty by default, see [chapter 01, step 6](01-immediate-steps.md#only-ssh-and-the-listed-ports)). |
| `docs/` | [ste100-checklist.md](docs/ste100-checklist.md): the rules for the text of the guide and of the scripts. [immediate-reference.md](docs/immediate-reference.md): the checks, the fixes and the tests of each step of `server/immediate.sh`. |
| `scripts/` | The scripts for developers. See [Scripts for developers](#scripts-for-developers). |
| `lint/` | `Containerfile` for the lint of the scripts and the Markdown files. |
| `tests/` | `test-content.sh` and its `Containerfile`. It makes sure in containers that the scripts and the SCAP content operate for each supported OS. |

[↑ Back to TOC](#table-of-contents)

## What this guide does not cover

- The security of your application: its code, its users, its passwords and its data.
- Protection from a DDoS attack. This is a service of the provider or of a network in front of the server.
- CIS Level 2.
- STIG.
- Physical security. This is the task of the provider.

This guide decreases the risk. It does not make a server fully safe. Read the scan report and make your own decision for each rule that failed.

[↑ Back to TOC](#table-of-contents)

## License

Copyright (C) 2026 UncleJS.

This program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

The full text of the license is in the file [LICENSE](LICENSE).

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
