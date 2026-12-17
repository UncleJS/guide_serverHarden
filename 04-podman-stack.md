# Chapter 04: Rootless Podman stack

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE) [![Language: ASD-STE100](https://img.shields.io/badge/Language-ASD--STE100-blue.svg)](https://www.asd-ste100.org/)

Do the steps of this chapter only on a server that runs a rootless Podman stack.
In such a stack, containers operate in a pod. Quadlet units start the pod. A normal user, not `root`, owns the units and controls them with `systemctl --user`.

The hardening of chapter 01 and chapter 02 changes items that rootless Podman uses: SSH users, the firewall, the umask, the mounts for `/tmp` and `/dev/shm`, AIDE, SELinux or AppArmor, and the journal.
This chapter tells you what to set, so that the stack and the hardening operate together.

Rules for this chapter:

- Run the commands on the server as `root`, unless the text says "as `<stack-user>`" or "on your computer".
- "RHEL family" is Rocky Linux, RHEL and AlmaLinux, versions 9 and 10. The main targets of this guide are Rocky Linux 10 and RHEL 10. "Ubuntu" is Ubuntu 24.04 LTS and 26.04 LTS. "Fedora" is Fedora Linux 44 and higher.
- Each section gives the operating systems that it applies to. Fedora has no CIS scan in this guide. Thus the CIS items of [step 6](#6-cis-items-that-affect-rootless-podman) apply to Fedora only if you set them yourself.
- Replace the values in `<...>` with your own values:
  - `<stack-user>` is the user that owns the stack. `<uid>` is the user ID of that user (`id -u <stack-user>`).
  - `<https-port>` and `<http-port>` are the high ports that the pod publishes for HTTPS and HTTP, for example `8443` and `8080`. `<port>` is a different port of an application.
  - `<db-port>` is the port of the database in the pod, for example `3306`.
  - `<pod>` is the name of the `.pod` unit without the extension. `<image>` is an image of your stack.
  - `<server>` is the address of the server. `<server-ip>` is its public IPv4 address.
- The text uses only named volumes. It does not use bind mounts.
- The tests of this chapter ran in rootless Podman containers on 2026-11-12, with the package versions of that date. The items that were not tested have the text "not tested".

## Table of Contents

- [0. Before you start](#0-before-you-start)
- [Operating systems and Podman versions](#operating-systems-and-podman-versions)
- [1. Packages](#1-packages)
- [2. Stack user](#2-stack-user)
- [3. inotify limit](#3-inotify-limit)
- [4. Access to the stack user](#4-access-to-the-stack-user)
  - [SSH and `AllowUsers`](#ssh-and-allowusers)
  - [Why `su` and plain `sudo` do not operate](#why-su-and-plain-sudo-do-not-operate)
- [5. Firewall and published ports](#5-firewall-and-published-ports)
  - [Ports below 1024](#ports-below-1024)
  - [Option A: redirect in firewalld](#option-a-redirect-in-firewalld)
  - [Option B: redirect in ufw](#option-b-redirect-in-ufw)
  - [Option C: lower `ip_unprivileged_port_start`](#option-c-lower-ip_unprivileged_port_start)
  - [IP forward](#ip-forward)
- [6. CIS items that affect rootless Podman](#6-cis-items-that-affect-rootless-podman)
  - [User namespaces](#user-namespaces)
  - [umask 027](#umask-027)
  - [`/tmp` and `/dev/shm` with `noexec`](#tmp-and-devshm-with-noexec)
  - [AIDE](#aide)
  - [Files in the container storage](#files-in-the-container-storage)
  - [SELinux and volumes](#selinux-and-volumes)
  - [AppArmor on Ubuntu](#apparmor-on-ubuntu)
  - [cgroups v2 delegation](#cgroups-v2-delegation)
  - [Journal](#journal)
- [7. Backups](#7-backups)
- [8. Make sure that the stack operates](#8-make-sure-that-the-stack-operates)
- [Next](#next)

## 0. Before you start

- [Chapter 01](01-immediate-steps.md#result) is complete.
- The server has an operating system with Podman 5. See the subsequent section.
- If the server must have the CIS scan, you read this chapter before you apply the remediation of [chapter 02](02-openscap-cis-l1.md). The remediation changes the firewall, the umask, the mounts and the kernel parameters.
- You know which ports the stack publishes, and which port the database uses.

[↑ Back to TOC](#table-of-contents)

## Operating systems and Podman versions

Quadlet `.pod` units are available from Podman 5.0. Podman 4 does not know the key `Pod=` in a `.container` unit.

| OS | Podman (package) | Quadlet `.pod` | CIS Level 1 Server scan |
|----|------------------|----------------|-------------------------|
| Rocky Linux 10.3, RHEL 10.3 | 6.1.4 (`appstream`) | Yes | Yes (tested in containers) |
| Rocky Linux 9, RHEL 9 (not tested) | Podman 5 from RHEL 9.5 | Yes, with Podman 5 | Yes |
| AlmaLinux 9.8 | 5.8.2 (`appstream`) | Yes | Yes |
| AlmaLinux 10.2 | 5.8.2 (`appstream`) | Yes | Yes |
| Ubuntu 24.04 LTS | 4.9.3 | No. Quadlet shows `unsupported key 'Pod' in group 'Container'`. | Yes |
| Ubuntu 26.04 LTS | 5.7.0 | Yes | No. Release v0.1.82 has no CIS profile for 26.04. |
| Fedora Linux 44 | 5.8.9 (`updates`) | Yes | No. The SCAP Security Guide has only a DRAFT CIS profile for Fedora. |
| Fedora Linux 45 | 6.1.3 | Yes | No |

The results:

- On Ubuntu, a stack with `.pod` units operates only on Ubuntu 25.04 or higher. Of the supported versions, only Ubuntu 26.04 is possible.
- Ubuntu 26.04 has no CIS content. Thus, on Ubuntu, a server for the stack gets only the immediate steps of [chapter 01](01-immediate-steps.md).
- Fedora Linux has no CIS scan in this guide. Thus, on Fedora, a server for the stack gets only the immediate steps of [chapter 01](01-immediate-steps.md#fedora-linux).
- If a server for the stack must have the CIS scan, use Rocky Linux 10 or RHEL 10.

Make sure, on the server:

```bash
podman --version
```

Result: `podman version 5.` and a minor version.

[↑ Back to TOC](#table-of-contents)

## 1. Packages

RHEL family and Fedora:

```bash
dnf install -y podman passt systemd-container
```

Ubuntu 26.04:

```bash
apt-get install -y podman passt uidmap dbus-user-session systemd-container catatonit
```

- `passt` gives the program `pasta`. Rootless Podman 5 uses `pasta` for the network of a pod.
- `systemd-container` gives the command `machinectl`. See [step 4](#4-access-to-the-stack-user).
- On the RHEL family and Fedora, SELinux needs the package `container-selinux`. It usually comes with `podman`. Make sure with `rpm -q container-selinux`. If it is not installed, install it with `dnf install -y container-selinux`.

Make sure:

```bash
command -v podman pasta machinectl
```

Result: three paths, for example `/usr/bin/podman`, `/usr/bin/pasta` and `/usr/bin/machinectl`. On Fedora, the paths start with `/usr/sbin`.

[↑ Back to TOC](#table-of-contents)

## 2. Stack user

The stack operates as a dedicated user. That user is not the admin user, and it cannot use `sudo`. If an attacker gets control of a container, the attacker gets only the rights of that user.

**WARNING:** Do not add `<stack-user>` to the group `wheel` (RHEL family and Fedora) or `sudo` (Ubuntu). Do not write a file for `<stack-user>` in `/etc/sudoers.d`.

1. Make the user. Do not set a password:

   ```bash
   useradd -m -s /bin/bash <stack-user>
   ```

2. Make sure that the user has a range of subordinate user IDs and group IDs:

   ```bash
   grep '^<stack-user>:' /etc/subuid /etc/subgid
   ```

   Result: one line in each file, in the format `<stack-user>:<start>:65536`. `useradd` adds the ranges automatically. The start value is different for each OS, for example `100000` on AlmaLinux 9, `524288` on Rocky Linux 10, RHEL 10, AlmaLinux 10 and Fedora, and `165536` on Ubuntu, when other users already have a range.

3. If a line is missing, add a range that no other user has. Then tell Podman about the new range:

   ```bash
   usermod --add-subuids 200000-265535 --add-subgids 200000-265535 <stack-user>
   machinectl shell <stack-user>@ /usr/bin/podman system migrate
   ```

4. Set linger to on. With linger, the user manager of systemd starts at boot, without a login. The Quadlet units then start at boot, and they continue to operate after you log out:

   ```bash
   loginctl enable-linger <stack-user>
   ```

Make sure:

```bash
loginctl show-user <stack-user> --property=Linger
id <stack-user>
sudo -l -U <stack-user>
```

Result:

- `Linger=yes`.
- The groups of `<stack-user>` do not contain `wheel` or `sudo`.
- `User <stack-user> is not allowed to run sudo`.

[↑ Back to TOC](#table-of-contents)

## 3. inotify limit

Each container uses inotify instances, for example for `conmon`. The kernel default is `128` instances for each user. All containers of the stack count against the limit of `<stack-user>`. If the limit is too low, a container does not start, and the log shows `Too many open files (os error 24)`.

1. Write a sysctl file:

   ```bash
   printf 'fs.inotify.max_user_instances=1024\n' > /etc/sysctl.d/90-inotify.conf
   ```

2. Load the file:

   ```bash
   sysctl --system
   ```

Make sure:

```bash
sysctl fs.inotify.max_user_instances
```

Result: `fs.inotify.max_user_instances = 1024` or a higher value.

[↑ Back to TOC](#table-of-contents)

## 4. Access to the stack user

To control the stack, use a shell of `<stack-user>` with a systemd user session. Use one of these methods from the admin user:

- `machinectl shell` (recommended). It opens a full login session for `<stack-user>`:

  ```bash
  sudo machinectl shell <stack-user>@
  systemctl --user status
  ```

- One command, without a shell:

  ```bash
  sudo systemctl --user -M <stack-user>@ status <pod>-pod.service
  ```

- `sudo -iu` with the runtime directory of the user:

  ```bash
  sudo -iu <stack-user> env XDG_RUNTIME_DIR=/run/user/<uid> systemctl --user status
  ```

Quadlet makes the unit `<pod>-pod.service` from the file `<pod>.pod`, and the unit `<name>.service` from the file `<name>.container`.

[↑ Back to TOC](#table-of-contents)

### SSH and `AllowUsers`

Chapter 01, [step 4](01-immediate-steps.md#4-ssh-daemon), writes the line `AllowUsers` in `/etc/ssh/sshd_config.d/01-hardening.conf`. The CIS rule `sshd_limit_user_access` also wants this line.

- If nobody logs in as `<stack-user>` through SSH, do not add `<stack-user>` to the line. The admin user logs in through SSH, and then uses `machinectl shell`. This is the recommended configuration. The stack user then has no SSH access.
- If a person or a deployment tool must log in as `<stack-user>` through SSH, add `<stack-user>` to the line. Give that user an SSH key in `~<stack-user>/.ssh/authorized_keys`, as for the admin user in [step 3](01-immediate-steps.md#3-admin-user-with-an-ssh-key) of chapter 01. Then test the configuration and load it again, as in step 4 of chapter 01.

A login through SSH also makes a full session with `XDG_RUNTIME_DIR`. Thus `systemctl --user` operates after an SSH login.

The remediation of chapter 02 writes `PermitRootLogin no` in `/etc/ssh/sshd_config.d/00-complianceascode-hardening.conf`. It does not write a line `AllowUsers`, and it does not change your line in `01-hardening.conf`. Thus add `<stack-user>` to that line yourself, if that user logs in through SSH.

Make sure:

```bash
sshd -T | grep -i '^allowusers'
```

Result: the admin user, and `<stack-user>` only if that user logs in through SSH.

[↑ Back to TOC](#table-of-contents)

### Why `su` and plain `sudo` do not operate

`systemctl --user` and rootless Podman find the user manager through the directory `/run/user/<uid>` (`XDG_RUNTIME_DIR`) and its D-Bus socket. `su - <stack-user>` and `sudo -u <stack-user> -i` do not start a new login session for `<stack-user>` in `systemd-logind`. They keep the environment of the session of the admin user, or they remove `XDG_RUNTIME_DIR`.

The results:

- `systemctl --user` shows `Failed to connect to bus` or `$DBUS_SESSION_BUS_ADDRESS and $XDG_RUNTIME_DIR not defined`.
- Podman shows `The cgroupv2 manager is set to systemd but there is no systemd user session available`, and uses `cgroupfs`. Containers that you start in this mode are not in the units of systemd.

Thus use `machinectl shell`, an SSH login, or `sudo -iu` with `XDG_RUNTIME_DIR` as in the previous section.

[↑ Back to TOC](#table-of-contents)

## 5. Firewall and published ports

Rootless Podman uses `pasta` for the network of the pod. `pasta` opens each published port on the host as `<stack-user>`. Rootless Podman does not change the rules of the firewall. Thus the firewall of the host controls the published ports as it controls all other ports.

**CAUTION:** Never publish the port of the database. Do not write `PublishPort=` for `<db-port>` in the `.pod` unit or in a `.container` unit. The containers of a pod use one network namespace. The application connects to the database on `127.0.0.1:<db-port>` in the pod.

1. Publish only the ports of the application in the `.pod` unit. Do not write an address before the port. Then the port is open on all addresses of the server, and the redirects of this chapter operate:

   ```ini
   [Pod]
   PublishPort=<https-port>:<https-port>
   PublishPort=<http-port>:<http-port>
   ```

2. Open a port of the application in the firewall only if clients connect to that port directly. For the ports `443` and `80`, see the subsequent sections.

   Also add each port that you open to `tailoring/firewall.allow` (one line, `<port>/tcp`). Step 6 of `server/immediate.sh` removes from the firewall each port that is not SSH and not in that file (see [chapter 01, step 6](01-immediate-steps.md#only-ssh-and-the-listed-ports)).

   RHEL family and Fedora:

   ```bash
   firewall-cmd --permanent --add-port=<port>/tcp
   firewall-cmd --reload
   ```

   Ubuntu:

   ```bash
   ufw allow <port>/tcp
   ```

3. Do not open `<db-port>` in the firewall.

Make sure:

```bash
firewall-cmd --list-all
ufw status verbose
```

Use the command for your firewall. Result: the SSH port and the ports of the application. `<db-port>` is not in the list. `server/immediate.sh --only 6` shows `PASS` for the firewall.

[↑ Back to TOC](#table-of-contents)

### Ports below 1024

A user that is not `root` cannot open a port below the value of `net.ipv4.ip_unprivileged_port_start`. The default value is `1024`. Thus rootless Podman cannot publish the ports `80` and `443`. The kernel parameter is valid for IPv4 and IPv6, and it is valid for each network namespace.

There are two methods to serve the ports `443` and `80`:

- A redirect in the firewall (option A or option B): the firewall sends port `443` to `<https-port>` and port `80` to `<http-port>`. The pod publishes only the high ports.
- A lower value of `net.ipv4.ip_unprivileged_port_start` (option C): the pod publishes `443` and `80` directly.

| Item | Redirect in the firewall | Lower `ip_unprivileged_port_start` |
|------|--------------------------|------------------------------------|
| Who can open the ports `80` to `1023` | Only `root` | Every user and every program on the server |
| The high port from the internet | firewalld: closed. ufw: open. | Not used |
| Connections from the server itself to `<server-ip>:443` | firewalld: an additional policy is necessary. ufw: rules in the chain `OUTPUT`. | They operate |
| IPv6 | An additional rule | Included |
| Address of the client in the application | The real address | The real address |
| CIS | No CIS rule. The redirect is part of the one firewall. | No CIS rule for this parameter |

Use a redirect. It keeps the ports below `1024` for `root`. Use option C only if the server has no other users and no other services, and you accept the risk.

**CAUTION:** CIS wants exactly one firewall framework. On the RHEL family, the CIS profile wants `firewalld` and wants the unit `nftables.service` disabled. On Ubuntu, the tailoring of this guide sets `var_network_filtering_service=ufw`, so the CIS checks and fixes use `ufw`. Fedora has no CIS scan, but it also uses `firewalld` (chapter 01, [step 6](01-immediate-steps.md#6-firewall)). Thus put the redirect in firewalld or in ufw. Do not add a separate nftables table, a unit `nftables.service`, or a script with `iptables` commands.

[↑ Back to TOC](#table-of-contents)

### Option A: redirect in firewalld

RHEL family and Fedora. These commands use the default zone. On Fedora Server, the default zone is `FedoraServer`. On Fedora Workstation, make `public` the default zone first, as in the [Fedora notes](01-immediate-steps.md#fedora-workstation) of chapter 01.

1. Add the redirects for IPv4:

   ```bash
   firewall-cmd --permanent --add-forward-port=port=443:proto=tcp:toport=<https-port>
   firewall-cmd --permanent --add-forward-port=port=80:proto=tcp:toport=<http-port>
   ```

2. Add the redirects for IPv6. A plain `forward-port` is valid only for IPv4:

   ```bash
   firewall-cmd --permanent --add-rich-rule='rule family=ipv6 forward-port port=443 protocol=tcp to-port=<https-port>'
   firewall-cmd --permanent --add-rich-rule='rule family=ipv6 forward-port port=80 protocol=tcp to-port=<http-port>'
   ```

3. Load the configuration:

   ```bash
   firewall-cmd --reload
   ```

Do not open `<https-port>` and `<http-port>` with `--add-port`. firewalld accepts the redirected connections automatically. The high ports stay closed from the internet. Step 6 of `server/immediate.sh` keeps the forward ports, the rich rules and the policy. They are not necessary in `tailoring/firewall.allow`.

A redirect in the zone does not change connections from the server itself. If a program on the server connects to `https://<server>/`, add a policy for the traffic of the host (optional).

**WARNING:** Always write `destination address=<server-ip>` in this policy. Without it, the rule sends all outgoing connections to port `443` to the local stack, also the connections to other servers. Then updates and API calls to the internet fail.

The policy for connections from the server itself to `<server-ip>`:

```bash
firewall-cmd --permanent --new-policy=stack-local
firewall-cmd --permanent --policy=stack-local --add-ingress-zone=HOST
firewall-cmd --permanent --policy=stack-local --add-egress-zone=ANY
firewall-cmd --permanent --policy=stack-local --add-rich-rule='rule family=ipv4 destination address=<server-ip> forward-port port=443 protocol=tcp to-port=<https-port> to-addr=127.0.0.1'
firewall-cmd --reload
```

Make sure:

```bash
firewall-cmd --list-forward-ports
firewall-cmd --list-rich-rules
nft list ruleset | grep -E 'redirect|dnat'
```

Result: the two redirects for IPv4, the two rules for IPv6, and the lines `redirect to :<https-port>` and `redirect to :<http-port>`.

On your computer:

```bash
curl -sS -o /dev/null -w '%{http_code}\n' https://<server>/
```

Result: the HTTP code of the application, for example `200`.

The redirect for IPv4 and the policy were tested on AlmaLinux 10.2 (firewalld 2.4.3). The rule for IPv6 makes the correct nftables rule, but a connection through IPv6 was not tested. AlmaLinux 9, Rocky Linux, RHEL and Fedora were not tested.

[↑ Back to TOC](#table-of-contents)

### Option B: redirect in ufw

Ubuntu 24.04 and 26.04. ufw reads the file `/etc/ufw/before.rules` for IPv4 and `/etc/ufw/before6.rules` for IPv6.

1. Make a copy of the two files:

   ```bash
   cp -a /etc/ufw/before.rules /etc/ufw/before.rules.orig
   cp -a /etc/ufw/before6.rules /etc/ufw/before6.rules.orig
   ```

2. Add this block at the top of `/etc/ufw/before.rules`, before the line `*filter`. Use the same block at the top of `/etc/ufw/before6.rules`:

   ```text
   *nat
   :PREROUTING ACCEPT [0:0]
   :OUTPUT ACCEPT [0:0]
   -A PREROUTING -p tcp --dport 443 -j REDIRECT --to-ports <https-port>
   -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-ports <http-port>
   -A OUTPUT -p tcp -m addrtype --dst-type LOCAL --dport 443 -j REDIRECT --to-ports <https-port>
   -A OUTPUT -p tcp -m addrtype --dst-type LOCAL --dport 80 -j REDIRECT --to-ports <http-port>
   COMMIT
   ```

   The rules in `PREROUTING` change the connections from other computers. The rules in `OUTPUT` change only the connections from the server to its own addresses.

3. Open the high ports. ufw filters the connection after the redirect. Thus it sees `<https-port>`, not `443`:

   ```bash
   ufw allow <https-port>/tcp
   ufw allow <http-port>/tcp
   ```

   Also add `<https-port>/tcp` and `<http-port>/tcp` to `tailoring/firewall.allow`. Else step 6 of `server/immediate.sh` removes these rules.

4. Load the configuration:

   ```bash
   ufw reload
   ```

With ufw, the high ports are also open directly from the internet. The application answers on `443` and on `<https-port>`.

Make sure:

```bash
iptables -t nat -S PREROUTING
ip6tables -t nat -S PREROUTING
ufw status verbose
```

Result: the two `REDIRECT` rules in each table, and `<https-port>/tcp` and `<http-port>/tcp` with `ALLOW IN`.

On your computer:

```bash
curl -sS -o /dev/null -w '%{http_code}\n' https://<server>/
```

Result: the HTTP code of the application, for example `200`.

This block was tested on Ubuntu 24.04 (ufw 0.36.2) for IPv4 and for `[::1]`. Ubuntu 26.04 was not tested.

[↑ Back to TOC](#table-of-contents)

### Option C: lower `ip_unprivileged_port_start`

**CAUTION:** With a lower value, every user and every program on the server can open the ports from that value to `1023`. A program that starts before the stack can open port `443` and get the connections of the clients. Chapter 01 recommends an SSH port below `1024`, because only `root` can open such a port. See [Optional: a different SSH port](01-immediate-steps.md#optional-a-different-ssh-port). If the SSH port is equal to or higher than the new value, that protection is gone.

1. Write a sysctl file. Use the lowest port that the stack publishes, not `0`:

   ```bash
   printf 'net.ipv4.ip_unprivileged_port_start=80\n' > /etc/sysctl.d/90-unprivileged-ports.conf
   sysctl --system
   ```

2. Publish `443` and `80` in the `.pod` unit, for example `PublishPort=443:<https-port>`.
3. Open `443` and `80` in the firewall, and add `443/tcp` and `80/tcp` to `tailoring/firewall.allow`, as in [step 5](#5-firewall-and-published-ports).

Make sure:

```bash
sysctl net.ipv4.ip_unprivileged_port_start
```

Result: `net.ipv4.ip_unprivileged_port_start = 80`.

[↑ Back to TOC](#table-of-contents)

### IP forward

The CIS profile sets IP forwarding to off: `net.ipv4.ip_forward = 0` and `net.ipv6.conf.all.forwarding = 0`. On Rocky Linux 10, RHEL 10 and AlmaLinux 10, it also sets the values for `default`. The remediation of [chapter 02](02-openscap-cis-l1.md) writes these values in `/etc/sysctl.d/`. Ubuntu 26.04 and Fedora have no CIS scan. On them, the remediation does not change these values.

On all operating systems of this chapter, a rootless stack with the default network of a pod operates with IP forwarding off:

- `pasta` receives each connection on a socket of the host and gives it to the network namespace of the pod. The kernel of the host does not forward packets. `slirp4netns`, the older network program of rootless Podman, operates in the same way.
- A redirect of option A or option B changes the port only. The packet stays on the server.

Thus keep IP forwarding off. Do not remove the forwarding rules from the scan.

A test with IP forwarding off for IPv4 and IPv6 showed: a client on a different computer got an answer from a port that `pasta` published.

Rootful Podman with a bridge network is different. The kernel of the host forwards the packets between the bridge and the network card. With IP forwarding off, those containers do not get connections. This guide does not use rootful containers. Custom networks of rootless Podman (`.network` units) were not tested with IP forwarding off.

Make sure, after the remediation:

```bash
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
```

Result: both values are `0`, and the published ports answer. See [step 8](#8-make-sure-that-the-stack-operates).

[↑ Back to TOC](#table-of-contents)

## 6. CIS items that affect rootless Podman

Chapter 01 and the CIS profile of chapter 02 set the items of this step. Each section gives the effect on rootless Podman and what to do.

The CIS profile applies only to the RHEL family and Ubuntu 24.04. Ubuntu 24.04 cannot operate a stack with `.pod` units. Thus, on a stack server, it applies only to the RHEL family. On Ubuntu 26.04 and Fedora, the CIS sections (umask, AIDE, files in the container storage) apply only if you set those items yourself. The other sections apply as written:

| Section | RHEL family | Ubuntu 26.04 | Fedora |
|---------|-------------|--------------|--------|
| [User namespaces](#user-namespaces) | Yes | Yes | Yes |
| [umask 027](#umask-027) | Yes (CIS) | Only if you set it | Only if you set it |
| [`/tmp` and `/dev/shm` with `noexec`](#tmp-and-devshm-with-noexec) | Yes | Yes | Yes |
| [AIDE](#aide) | Yes (CIS) | Only if you install AIDE | Only if you install AIDE |
| [Files in the container storage](#files-in-the-container-storage) | Yes (CIS) | No | No |
| [SELinux and volumes](#selinux-and-volumes) | Yes | No | Yes |
| [AppArmor on Ubuntu](#apparmor-on-ubuntu) | No | Yes | No |
| [cgroups v2 delegation](#cgroups-v2-delegation) | Yes | Yes | Yes |
| [Journal](#journal) | Yes | Yes | Yes |

[↑ Back to TOC](#table-of-contents)

### User namespaces

Rootless Podman makes a user namespace for each container. If `user.max_user_namespaces` is `0`, rootless Podman does not operate.

The CIS Level 1 Server profile does not set this parameter. In release 0.1.82, the rule `sysctl_user_max_user_namespaces` is in the profiles `cui` and `ospp` of AlmaLinux 9. It is not in the profiles `stig` and `anssi`. In the content for Rocky Linux 10, RHEL 10 (0.1.83) and AlmaLinux 10, no profile selects it. The content for Ubuntu 24.04 does not have this rule. Ubuntu 26.04 and Fedora have no CIS scan, thus the kernel default applies. If you use a different profile or a different tailoring, make sure that it does not set the value `0`.

Make sure:

```bash
sysctl user.max_user_namespaces
grep -rs max_user_namespaces /etc/sysctl.conf /etc/sysctl.d/
```

Result: a value higher than `0`, for example the kernel default. The `grep` command shows no line, or a line with a value higher than `0`.

[↑ Back to TOC](#table-of-contents)

### umask 027

The CIS profile sets the umask `027` in `/etc/login.defs`, `/etc/profile` and `/etc/bashrc` (Ubuntu: `/etc/bash.bashrc`). New files of `<stack-user>` then get the mode `0640`, and new directories get `0750`. Ubuntu 26.04 and Fedora have no CIS scan, thus the guide does not set the umask `027` on them. Do the steps of this section on them only if you set such a umask yourself.

The effects on the stack:

- In a container, the umask stays `0022`. Podman sets it. Files that a container writes to a named volume do not change.
- `COPY` in a `Containerfile` keeps the mode of the file in the build context. A file with `0640` and the owner `root` stays `0640` in the image. A process in the container that runs as a different user cannot read the file. The error is `Permission denied`.

Do one of these steps for the files that a process reads that is not `root`:

- Set the mode in the `Containerfile`:

  ```dockerfile
  COPY --chmod=0644 <file> <destination>
  ```

- Or set the modes in the build context before the build, as `<stack-user>`:

  ```bash
  chmod -R u=rwX,go=rX <build-context>
  ```

Keep the mode `0600` or `0640` for files with secrets.

Make sure, as `<stack-user>`, after the build:

```bash
podman run --rm --user <app-uid> <image> cat <destination>
```

Result: the contents of the file, and no `Permission denied`. `<app-uid>` is the user ID of the process in the container. A process with group ID `0` can read the file also with mode `0640`. Thus do this test with the real user ID and group ID of the process, for example `--user 1000:1000`.

[↑ Back to TOC](#table-of-contents)

### `/tmp` and `/dev/shm` with `noexec`

Chapter 01, [step 10](01-immediate-steps.md#mounts-for-tmp-and-devshm), mounts `/tmp` and `/dev/shm` with `noexec`. The CIS profile also wants `noexec` for `/var/tmp`, if `/var/tmp` is a separate mount.

- Rootless Podman keeps images, containers and named volumes in `~<stack-user>/.local/share/containers/storage`, and runtime files in `/run/user/<uid>`. These are not in `/tmp` or `/dev/shm`.
- Each container gets its own `/dev/shm`, a `tmpfs` of 64 MB. The mount options of `/dev/shm` of the host do not apply to it.
- Podman copies images through `/var/tmp` (`image_copy_tmp_dir` in `containers.conf`). The environment variable `TMPDIR` changes this directory.

If a build or a tool fails with `Permission denied` for a file in `/tmp` or `/var/tmp`, set `TMPDIR` for that command to a directory in the home of `<stack-user>`. As `<stack-user>`:

```bash
mkdir -p ~/.local/tmp
TMPDIR=~/.local/tmp podman build -t <image> <build-context>
```

Do not remove `noexec` from the mounts. A build of this chapter with `noexec` was not tested.

[↑ Back to TOC](#table-of-contents)

### AIDE

The CIS profile installs AIDE and makes its database. AIDE reports each changed file. The storage of Podman changes all the time: layers, containers and the data of the volumes. If AIDE examines this directory, each report is full of changes, and you do not see a real change.

- RHEL family: the default `/etc/aide.conf` does not examine `/home`. If you do not add `/home`, no change is necessary.
- Fedora: the guide does not install AIDE, because Fedora has no CIS scan. If you install AIDE, the default `/etc/aide.conf` does not examine `/home` (the line `/home` is a comment). Use the commands of the RHEL family.
- Ubuntu 26.04: the guide does not install AIDE, because Ubuntu 26.04 has no CIS scan. If you install AIDE, use the commands for Ubuntu.
- Ubuntu: the default configuration examines all of `/` (file `/etc/aide/aide.conf.d/99_aide_root`). Thus the exclude is necessary.

1. Add the exclude.

   RHEL family and Fedora (only if the configuration examines the home of `<stack-user>`):

   ```bash
   printf '!/home/<stack-user>/\\.local/share/containers\n' >> /etc/aide.conf
   ```

   Ubuntu:

   ```bash
   printf '!/home/<stack-user>/\\.local/share/containers\n' > /etc/aide/aide.conf.d/99_aide_local_podman
   ```

   The name of the file must contain only letters, digits, `_` and `-`. AIDE does not read other names in this directory.

2. Make the database again, so that AIDE uses the new configuration.

   RHEL family and Fedora:

   ```bash
   aide --init
   mv /var/lib/aide/aide.db.new.gz /var/lib/aide/aide.db.gz
   ```

   Ubuntu:

   ```bash
   aideinit -y -f
   ```

Make sure.

RHEL family and Fedora:

```bash
aide --config-check
aide -p f:/home/<stack-user>/.local/share/containers/x
```

Ubuntu:

```bash
aide --config /etc/aide/aide.conf --config-check
aide --config /etc/aide/aide.conf -p f:/home/<stack-user>/.local/share/containers/x
```

Result: no error, and the line for the path starts with `[ ]`. On Ubuntu, the line also contains `negative rule`.

The stack data is now not in AIDE. The backup and the restore test of [step 7](#7-backups) protect it.

[↑ Back to TOC](#table-of-contents)

### Files in the container storage

Rootless Podman writes the files of the images, the containers and the volumes with the subordinate user IDs and group IDs of `<stack-user>`, for example `524288`. No user in `/etc/passwd` has these IDs. Some files of the images are writable by all users, for example a `/tmp` directory in an image.

The effects on the scan of chapter 02 (RHEL family only. Ubuntu 26.04 and Fedora have no CIS scan):

- The rules `no_files_or_dirs_unowned_by_user` and `no_files_or_dirs_ungroupowned` (version 10), `no_files_unowned_by_user` and `file_permissions_ungroupowned` (version 9), and similar rules for files without a known owner or group can fail because of the files in `~<stack-user>/.local/share/containers`. These rules have no automatic fix. Look at the list of files in the report. If all files are in the container storage, the result is not a problem of the server. Write the reason in your list of known failures. See [Known failures](03-workable-server.md#known-failures).
- The rule `file_permissions_unauthorized_world_writable` has a fix. The fix can remove the write permission for all users from files in the container storage. Then a container can fail.

**CAUTION:** Read the fix of `file_permissions_unauthorized_world_writable` in the fix script before you apply the remediation. If the fix touches `~<stack-user>/.local/share/containers`, remove the rule from the remediation or stop the stack before the remediation and make sure that the stack operates after it. See [step 8](#8-make-sure-that-the-stack-operates).

Make sure, after the remediation, as `<stack-user>`:

```bash
podman ps -a --format '{{.Names}} {{.Status}}'
```

Result: all containers of the stack have the status `Up`.

This section uses the results of the scan in containers. A remediation on a server with a stack was not tested.

[↑ Back to TOC](#table-of-contents)

### SELinux and volumes

RHEL family and Fedora. Keep SELinux in the mode `Enforcing`, as in [step 9](01-immediate-steps.md#9-selinux-or-apparmor) of chapter 01. On the RHEL family, the CIS profile wants it too.

- Podman starts each container with the type `container_t` and a unique MCS label.
- Podman gives a named volume the label `container_file_t` automatically. No option is necessary.
- The options `:z` and `:Z` are only for bind mounts. This guide does not use bind mounts. Never use `:Z` on a home directory or a system directory. It changes the label of all files in it.

Make sure, as `<stack-user>`:

```bash
getenforce
podman run --rm <image> cat /proc/self/attr/current
```

Result: `Enforcing`, and a label that contains `container_t`.

If a container gets `Permission denied` with SELinux, read the denials as `root`. Do not set SELinux to `Permissive`:

```bash
ausearch -m AVC -ts recent
```

The SELinux items were not tested. SELinux does not operate in a container.

[↑ Back to TOC](#table-of-contents)

### AppArmor on Ubuntu

Ubuntu 24.04 and later set `kernel.apparmor_restrict_unprivileged_userns = 1` in `/usr/lib/sysctl.d/10-apparmor.conf`. Then only a program with an AppArmor profile that permits `userns` can make a user namespace. Ubuntu 26.04 also sets `kernel.apparmor_restrict_unprivileged_unconfined = 1`.

Ubuntu has profiles with `userns` for `podman`, `crun`, `runc`, `buildah` and `slirp4netns`. Thus rootless Podman operates with the restriction.

- Keep both parameters at `1`. Do not set them to `0`.
- Do not change the profiles `podman`, `crun`, `runc` and `buildah` to the mode `enforce`. They have the flag `unconfined` and only permit user namespaces.
- If a container does not start, read the denials of AppArmor:

  ```bash
  journalctl -k | grep -i 'apparmor="DENIED"'
  ```

Make sure:

```bash
sysctl kernel.apparmor_restrict_unprivileged_userns
aa-status | grep -E 'podman|crun'
```

Result: `kernel.apparmor_restrict_unprivileged_userns = 1`, and the profiles `podman` and `crun`.

On Ubuntu, the stack operates only on 26.04, and 26.04 has no CIS scan. Thus the CIS rules for AppArmor do not apply to a stack server on Ubuntu.

[↑ Back to TOC](#table-of-contents)

### cgroups v2 delegation

All supported operating systems use cgroups v2. Rootless Podman can set a limit for a container only for the controllers that systemd gives to the user manager (`Delegate=` in `user@.service`).

| OS | systemd | Default controllers for the user |
|----|---------|----------------------------------|
| Rocky Linux 10, RHEL 10 | 257 | `memory pids cpu` |
| Rocky Linux 9, RHEL 9 (not tested) | 252 | `memory pids` (the same systemd version as AlmaLinux 9) |
| AlmaLinux 9 | 252 | `memory pids` |
| AlmaLinux 10 | 257 | `memory pids cpu` |
| Ubuntu 24.04 | 255 | `memory pids cpu` |
| Ubuntu 26.04 | 259 | `memory pids cpu` |
| Fedora Linux 44 | 259 | `memory pids cpu` |
| Fedora Linux 45 | 262 | `memory pids cpu` |

If the units set a limit for the CPU (AlmaLinux 9, Rocky Linux 9, RHEL 9), for `cpuset` or for IO, give the controllers to the user manager. The procedure is the same on all operating systems of this chapter.

**CAUTION:** The new value is valid only after the user manager starts again. The command in step 3 stops all containers of `<stack-user>`. Do it in a maintenance window, or reboot the server.

1. Write a drop-in file:

   ```bash
   mkdir -p /etc/systemd/system/user@.service.d
   printf '[Service]\nDelegate=cpu cpuset io memory pids\n' > /etc/systemd/system/user@.service.d/delegate.conf
   ```

2. Load the configuration of systemd:

   ```bash
   systemctl daemon-reload
   ```

3. Start the user manager again:

   ```bash
   systemctl restart user@<uid>.service
   ```

Make sure:

```bash
stat -fc %T /sys/fs/cgroup
cat /sys/fs/cgroup/user.slice/user-<uid>.slice/user@<uid>.service/cgroup.controllers
```

Result: `cgroup2fs`, and the line contains `pids` and `memory`. After the drop-in, it also contains `cpu`, `cpuset` and `io`.

[↑ Back to TOC](#table-of-contents)

### Journal

Podman uses the log driver `journald` when the journal operates. Then the logs of the containers go to the journal of `<stack-user>`. The CIS profile wants a persistent journal with compression. Chapter 01, [step 10](01-immediate-steps.md#journal), sets `SystemMaxUse=500M`. That limit is valid for all files in `/var/log/journal`, also for the journal of `<stack-user>`.

**CAUTION:** An application with many log lines can fill the 500 MB in a short time. Then journald deletes the old entries of the system too, and you lose the tracks of an incident.

1. Find the log driver, as `<stack-user>`:

   ```bash
   podman info --format '{{.Host.LogDriver}}'
   ```

   Result: `journald`.

2. Look at the size of the journal after some days of operation:

   ```bash
   journalctl --disk-usage
   ```

3. If the journal is near the limit, increase `SystemMaxUse` in `/etc/systemd/journald.conf.d/10-hardening.conf`. Add `MaxRetentionSec` for a fixed time of retention, for example 90 days:

   ```ini
   [Journal]
   Storage=persistent
   SystemMaxUse=2G
   MaxRetentionSec=90day
   Compress=yes
   ```

4. Start journald again:

   ```bash
   systemctl restart systemd-journald
   ```

Read the logs of the stack, as `<stack-user>`:

```bash
journalctl --user -u <pod>-pod.service -u <name>.service --since '2026-11-12 08:00:00'
```

As `root`:

```bash
journalctl _UID=<uid> --since '2026-11-12 08:00:00'
```

The journal shows the times in the time zone of the server. Chapter 01 sets UTC.

[↑ Back to TOC](#table-of-contents)

## 7. Backups

The data of the stack is in the named volumes. The volumes are in `~<stack-user>/.local/share/containers/storage/volumes`. Put them in the off-host backup of chapter 01, [step 12](01-immediate-steps.md#12-backups).

**CAUTION:** Do not copy the files of a database while the database operates. The copy can be damaged. Make a dump of the database with its own tool, or stop the pod before the copy.

Put these items in the backup:

- A dump of each database.
- The other named volumes. As `<stack-user>`, `podman volume export <volume> > <volume>.tar` writes the contents of one volume to a file.
- The Quadlet units in `~<stack-user>/.config/containers/systemd/`.
- The Podman secrets, or the source of the secrets. Keep them encrypted.
- The files of this chapter in `/etc`: the sysctl files, the drop-in for `user@.service`, the firewall configuration and the AIDE exclude.

Do the restore test of chapter 01 also for the stack: restore the volumes and the units on a different server, start the pod, and make sure that the application shows its data.

[↑ Back to TOC](#table-of-contents)

## 8. Make sure that the stack operates

Do this procedure after the steps of this chapter, after the remediation of chapter 02, and after each reboot.

1. Linger is on:

   ```bash
   loginctl show-user <stack-user> --property=Linger
   ```

   Result: `Linger=yes`.

2. Open a shell of `<stack-user>`:

   ```bash
   machinectl shell <stack-user>@
   ```

3. As `<stack-user>`, make sure that Podman has the correct environment:

   ```bash
   podman info --format '{{.Host.CgroupsVersion}} {{.Host.NetworkBackend}} {{.Host.RootlessNetworkCmd}} {{.Host.Security.Rootless}}'
   ```

   Result: `v2 netavark pasta true`.

4. As `<stack-user>`, run a container:

   ```bash
   podman run --rm <image> true && echo OK
   ```

   Result: `OK`.

5. As `<stack-user>`, make sure that the pod operates:

   ```bash
   systemctl --user is-active <pod>-pod.service
   podman pod ps
   ```

   Result: `active`, and the pod with the status `Running`.

6. Close the shell. As `root`, make sure that only the ports of the application are open:

   ```bash
   ss -Htlnp | grep pasta
   ss -Htln "sport = :<db-port>"
   ```

   Result: `pasta` opens `<https-port>` and `<http-port>` (or `443` and `80` with option C). The second command shows no line. If a different service on the host uses `<db-port>`, the second command shows that service. Then make sure that it is not `pasta`.

7. On your computer, make sure that the published ports answer and the port of the database does not:

   ```bash
   curl -sS -o /dev/null -w '%{http_code}\n' https://<server>/
   nmap -Pn -p 22,80,443,<https-port>,<http-port>,<db-port> <server>
   ```

   Result:

   - The HTTP code of the application, for example `200`.
   - `443` and `80` are `open`.
   - `<db-port>` is `filtered` or `closed`.
   - With option A, `<https-port>` and `<http-port>` are `filtered`. With option B, they are `open`.

8. Reboot the server. Do not log in as `<stack-user>`. Do step 6 and step 7 again.

   Result: the same results. The stack starts without a login.

[↑ Back to TOC](#table-of-contents)

## Next

- Go back to the [README](README.md#order-of-work) for the order of the chapters.
- If the server must have the CIS scan, continue with [chapter 02](02-openscap-cis-l1.md), and read [chapter 03](03-workable-server.md) before the remediation.
- After the remediation, do [step 8](#8-make-sure-that-the-stack-operates) of this chapter again.

[↑ Back to TOC](#table-of-contents)

---

© 2026 UncleJS — Licensed under [AGPL-3.0-or-later](https://www.gnu.org/licenses/agpl-3.0.txt)
