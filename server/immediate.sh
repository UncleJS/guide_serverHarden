#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# shellcheck disable=SC2329 # run_fixes calls the fix functions with eval.
# immediate.sh - examine and do the immediate steps of chapter 01 on a new VPS.
#
# Usage: sudo ./server/immediate.sh [--apply] [--admin-user <name>] [--ssh-port <port>]
#                                   [--only <n,n,...>] [-h|--help]
#
# Run the script as root on the VPS. The step numbers are the section numbers of
# 01-immediate-steps.md.
#
# Operating systems: AlmaLinux, Rocky Linux and RHEL (9 and 10), Fedora Linux (44 and
# higher; Server and Workstation) and Ubuntu (24.04 and 26.04). On Fedora Workstation, the
# script does not install or start an SSH server, and it does not disable the desktop services.
#
# Report mode (the default): the script changes nothing. For each item of a step, it
# prints one line:
#   PASS|WARN|FAIL|INFO  step <n>: <text>
# A line "Fix: <command>" follows the WARN items and the FAIL items, and some INFO
# items. It gives the command or the manual work that corrects them. In step 4, one
# Fix line follows all FAIL lines of the sshd values.
#
# --apply: the script examines each step, and then it does the changes for the items
# that are not PASS. Before each change, it asks for a confirmation (y/N). If there is
# no answer "y", it does not do the change. After all steps, it shows the report again.
# - The script keeps a copy of each file that it replaces or extends:
#   <file>.<yyyy-MM-dd_HH-mm-ss>.bak
# - The script never reboots the server. If a change is done but a reboot is necessary
#   to apply it, the script tells you ("done, a reboot is necessary").
# - Step 4 does not change the SSH server if the admin user has no SSH key that sshd can use,
#   no password or is not in the group for sudo. It also does not change the SSH
#   server if /etc/ssh/sshd_config has no line 'Include /etc/ssh/sshd_config.d/*.conf'.
# - Some items stay manual work, for example the SSH key on your computer.
#
# Options:
#   --apply              Do the changes, with a confirmation before each change.
#   --admin-user <name>  The admin user of step 3. Steps 3 and 4 use it.
#                        Without it, step 4 does not change the SSH server.
#   --ssh-port <port>    SSH must use this port, not 22. Steps 4, 6 and 11 use it.
#   --only <n,n,...>     Do only the steps with these numbers (0 to 11). Example: --only 4,6
#   -h, --help           Show this help.
#
# Steps: 0 before you start, 1 SSH keys of the admin user and updates,
# 2 root password, time and host name,
# 3 admin user, 4 SSH daemon, 5 unknown keys and users (report only),
# 6 firewall (only SSH and the ports of tailoring/firewall.allow),
# 7 services (Cockpit only on 127.0.0.1), 8 automatic updates, 9 SELinux or AppArmor,
# 10 journal (RHEL family: the only log service), swap, /tmp and /dev/shm,
# 11 fail2ban (optional: only with --only 11).
# Step 12 (backups) is manual work. The script has no step 12.
#
# Exit codes:
#   0  No item has the result FAIL. With --apply: no item has the result FAIL in the
#      report after the changes, and no change failed. A reboot that is necessary
#      does not change the exit code.
#   1  One item or more has the result FAIL, or an error occurred. With --apply: also
#      if one change or more failed.
#   2  The usage is not correct.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

usage() { sed -n '5,/^set -euo pipefail$/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0"; }
usage_error() { printf '%s UTC ERROR: %s Use --help.\n' "$(utc_now)" "$*" >&2; exit 2; }

# ---------------------------------------------------------------- options
APPLY=0
ADMIN_USER=""
SSH_PORT=""
SSH_PORT_SET=0
ONLY=""
while (($# > 0)); do
  case "$1" in
    --apply) APPLY=1 ;;
    --admin-user|--ssh-port|--only)
      (($# >= 2)) || usage_error "The option $1 must have a value."
      case "$1" in
        --admin-user) ADMIN_USER="$2" ;;
        --ssh-port) SSH_PORT="$2"; SSH_PORT_SET=1 ;;
        --only) ONLY="$2" ;;
      esac
      shift ;;
    --admin-user=*) ADMIN_USER="${1#*=}" ;;
    --ssh-port=*) SSH_PORT="${1#*=}"; SSH_PORT_SET=1 ;;
    --only=*) ONLY="${1#*=}" ;;
    -h|--help) usage; exit 0 ;;
    *) usage_error "Unknown option: $1." ;;
  esac
  shift
done

if [[ -n "$ADMIN_USER" ]]; then
  [[ "$ADMIN_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] \
    || usage_error "The user name '${ADMIN_USER}' is not correct. Use lower case letters, digits, '_' and '-'."
  [[ "$ADMIN_USER" != root ]] || usage_error "The admin user cannot be root."
fi
if ((SSH_PORT_SET)); then
  if ! [[ "$SSH_PORT" =~ ^[0-9]{1,5}$ ]] || ((10#$SSH_PORT < 1 || 10#$SSH_PORT > 65535)); then
    usage_error "The SSH port '${SSH_PORT}' is not correct. Use a number from 1 to 65535."
  fi
  SSH_PORT="$((10#$SSH_PORT))"
fi
STEPS=(0 1 2 3 4 5 6 7 8 9 10)
if [[ -n "$ONLY" ]]; then
  [[ "$ONLY" =~ ^[0-9]+(,[0-9]+)*$ ]] || usage_error "The value of --only must be step numbers with commas, for example 4,6."
  STEPS=()
  for n in 0 1 2 3 4 5 6 7 8 9 10 11; do
    [[ ",${ONLY}," == *",${n},"* ]] && STEPS+=("$n")
  done
  for n in ${ONLY//,/ }; do
    [[ "$n" =~ ^(0|[1-9]|10|11)$ ]] || usage_error "Step '${n}' does not exist in the script. Use the numbers 0 to 11. Step 12 is manual work."
  done
fi

# ---------------------------------------------------------------- small tools
# pick <text for the RHEL family> <text for Ubuntu>
pick() { if [[ "$OS_FAMILY" == rhel ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
install_cmd() { pick "dnf -y install $*" "apt-get -y install $*"; }

# backup_file <file>: keep a copy of the file before a change.
backup_file() {
  local bak
  [[ -e "$1" ]] || return 0
  bak="$1.$(utc_stamp).bak"
  cp -p "$1" "$bak" || { log "The script cannot write the copy ${bak}. The file $1 did not change."; return 1; }
  log "Wrote a copy of $1: ${bak}"
}

# write_file <file> <mode> <content>: write the file if its content is different.
write_file() {
  local file="$1" mode="$2" content="$3"
  if [[ -f "$file" && "$(cat "$file")" == "$content" ]]; then
    chmod "$mode" "$file" || return 1
    log "The file ${file} has the correct content."
    return 0
  fi
  backup_file "$file" || return 1
  (umask 077; printf '%s\n' "$content" > "$file") || return 1
  chmod "$mode" "$file" || return 1
  log "Wrote ${file}."
}

mem_kib() { awk '$1 == "MemTotal:" {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0; }
unit_state() { systemctl is-enabled "$1" 2>/dev/null || true; }
unit_active() { systemctl is-active --quiet "$1" 2>/dev/null; }
# enable_now <unit> ...: enable and start the units, then make sure that they stay active.
enable_now() {
  local u
  systemctl enable --now "$@" || return 1
  sleep 3
  for u in "$@"; do
    if ! unit_active "$u"; then
      log "The unit ${u} is not active after the start. Examine: systemctl status ${u}"
      return 1
    fi
  done
}
# key_count <file>: the number of key lines in an authorized_keys file.
key_count() { grep -cE '^[[:space:]]*[^#[:space:]]' "$1" 2>/dev/null || true; }

VIRT=""
IN_CONTAINER=0
detect_virt() {
  if have systemd-detect-virt; then
    VIRT="$(systemd-detect-virt 2>/dev/null || true)"
    if systemd-detect-virt --container --quiet 2>/dev/null; then IN_CONTAINER=1; fi
  elif [[ -f /run/.containerenv || -f /.dockerenv || -s /run/systemd/container ]]; then
    VIRT=container
    IN_CONTAINER=1
  fi
}

# ssh_ports_wanted: the ports that the firewall must permit for SSH. These are the ports
# of the SSH server now and the port of --ssh-port. If sshd is not installed, only the
# port of --ssh-port.
ssh_ports_wanted() {
  { if have sshd; then sshd_ports; fi; ((SSH_PORT_SET)) && echo "$SSH_PORT"; } | awk '!seen[$0]++'
}

# sshd_dump_ok: true if sshd is not installed, or if 'sshd -T' operates. If 'sshd -T' stops
# with an error, sshd_ports gives only the port 22, and the real ports are not known.
# A change that can close an SSH port must not use that value. Logs the problem.
sshd_dump_ok() {
  have sshd || return 0
  if ! sshd -T >/dev/null 2>&1; then
    if [[ "$OS_FAMILY" == ubuntu && ! -d /run/sshd ]]; then
      log "'sshd -T' stopped with an error because the directory /run/sshd is missing. The script cannot find the SSH ports. Run: mkdir -p /run/sshd. Then run the script again."
    else
      log "'sshd -T' stopped with an error. The script cannot find the SSH ports. Correct the SSH configuration first (sshd -t)."
    fi
    return 1
  fi
}

# ssh_rules_ok: true if the rules of the firewall permit SSH on each port of ssh_ports_wanted.
# Logs the problem and returns 1 if a port is not permitted or if 'sshd -T' stops with an error.
ssh_rules_ok() {
  local p
  sshd_dump_ok || return 1
  for p in $(ssh_ports_wanted); do
    if ! firewall_port_allowed "$p"; then
      log "The rules do not permit SSH on the port ${p}."
      return 1
    fi
  done
}

# is_desktop: Fedora with a desktop (Fedora Workstation, or a display manager is enabled).
# On a desktop, the script does not disable the desktop services, and it reports
# the automatic updates of GNOME Software (PackageKit).
is_desktop() {
  is_fedora || return 1
  [[ "$OS_VARIANT_ID" == workstation || -e /etc/systemd/system/display-manager.service ]]
}

fw_active() {
  if [[ "$OS_FAMILY" == rhel ]]; then
    have firewall-cmd && firewall-cmd --state >/dev/null 2>&1
  else
    have ufw && [[ "$(ufw status 2>/dev/null | sed -n 1p)" == "Status: active" ]]
  fi
}

selinux_on() { have getenforce && [[ "$(getenforce 2>/dev/null || true)" =~ ^(Enforcing|Permissive)$ ]]; }

# ---------------------------------------------------------------- changes
# want_fix <question> <command> [<argument> ...]: in apply mode, keep a change for run_fixes.
# want_fix_tty: the same, for a command that reads the terminal (passwd).
FIX_Q=()
FIX_C=()
FIX_TTY=()
want_fix() {
  ((APPLY)) || return 0
  FIX_Q+=("$1"); shift
  FIX_C+=("$(printf '%q ' "$@")")
  FIX_TTY+=(0)
}
want_fix_tty() {
  ((APPLY)) || return 0
  [[ -t 0 ]] || { log "Step ${STEP}: '${*:2}' must have a terminal. Run it yourself."; return 0; }
  FIX_Q+=("$1"); shift
  FIX_C+=("$(printf '%q ' "$@")")
  FIX_TTY+=(1)
}

N_DONE=0
N_NOT_DONE=0
N_ERROR=0
N_REBOOT=0
# need_reboot <text>: a fix calls this if its change is done, but only a reboot applies it.
FIX_REBOOT=""
need_reboot() { FIX_REBOOT="$1"; }
# ask <question>: confirm, and start a new line if the answer did not come from a terminal.
ask() {
  local rc=0
  confirm "$1" || rc=$?
  [[ -t 0 ]] || echo
  return "$rc"
}
run_fixes() {
  local i rc
  for i in "${!FIX_Q[@]}"; do
    if ask "Step ${STEP}: ${FIX_Q[i]}?"; then
      log "Step ${STEP}: start: ${FIX_Q[i]}"
      rc=0
      FIX_REBOOT=""
      if ((FIX_TTY[i])); then
        eval "${FIX_C[i]}" || rc=$?
      else
        eval "${FIX_C[i]}" </dev/null || rc=$?
      fi
      if ((rc == 0)) && [[ -n "$FIX_REBOOT" ]]; then
        N_DONE=$((N_DONE + 1)); N_REBOOT=$((N_REBOOT + 1))
        log "Step ${STEP}: done, a reboot is necessary: ${FIX_REBOOT}"
      elif ((rc == 0)); then
        N_DONE=$((N_DONE + 1)); log "Step ${STEP}: done."
      else
        N_ERROR=$((N_ERROR + 1)); log "Step ${STEP}: the change failed (exit code ${rc}). Read the output above."
      fi
    else
      N_NOT_DONE=$((N_NOT_DONE + 1)); log "Step ${STEP}: no change."
    fi
  done
  FIX_Q=(); FIX_C=(); FIX_TTY=()
}

# ---------------------------------------------------------------- step 0
step_0() {
  STEP=0
  local addr=""
  case "$VIRT" in
    "") info "systemd-detect-virt is not available. The script cannot find the type of the VPS."
        fix_hint "Manual work: find the type of the VPS in the web page of the provider." ;;
    none) info "The server is not a virtual machine (systemd-detect-virt: none)." ;;
    openvz|lxc|lxc-libvirt)
        fail "The VPS is of the container type (${VIRT}). SELinux, auditd and rootless Podman do not operate there."
        fix_hint "Use a KVM VPS." ;;
    *)  if ((IN_CONTAINER)); then
          warn "The script runs in a container (${VIRT}), not on a VPS. Many items do not apply."
          fix_hint "Run the script as root on the VPS."
        else
          pass "The VPS is a full virtual machine (${VIRT})."
        fi ;;
  esac
  if systemd_up; then
    pass "systemd is the init system."
  else
    warn "systemd does not operate. The script cannot examine or change the services."
    fix_hint "Run the script as root on the VPS."
  fi
  info "Make a snapshot, log in through the console and examine the cloud firewall of the provider. The script cannot do this."
  fix_hint "Manual work: chapter 01, step 0."
  if have ip; then
    addr="$(ip -brief address 2>/dev/null | awk '$1 != "lo" {for (i = 3; i <= NF; i++) printf "%s ", $i}' || true)"
  fi
  info "Record these values. Addresses: ${addr:-unknown (the command ip is not installed)}. SSH ports: $(sshd_ports | paste -sd ' ' -)."
}

# ---------------------------------------------------------------- step 1
fix_upgrade() {
  if [[ "$OS_FAMILY" == rhel ]]; then
    dnf -y upgrade
  else
    apt-get update || return 1
    DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef \
      -o Dpkg::Options::=--force-confold full-upgrade
  fi
}

# step_1_keys: before any change, make sure that the admin user can log in with an SSH key.
# Step 4 stops the root login and the password login through SSH. Without a key that sshd
# accepts, only the console of the provider is left. A second key is the backup.
step_1_keys() {
  local members problem n
  if [[ -z "$ADMIN_USER" ]]; then
    members="$(getent group "$ADMIN_GROUP" | cut -d: -f4 | tr ',' ' ' || true)"
    warn "No admin user is given. The script cannot examine the SSH keys. Members of the group ${ADMIN_GROUP}: ${members:-none}."
    fix_hint "Run the script again with --admin-user <name>."
    return 0
  fi
  if ! user_exists "$ADMIN_USER"; then
    fail "The user ${ADMIN_USER} does not exist. Make the user and add your SSH key before step 4 (chapter 01, step 3)."
    fix_hint "Step 3 makes the user. Then on your computer: ssh-copy-id -i ~/.ssh/id_ed25519.pub ${ADMIN_USER}@<server>"
    return 0
  fi
  if ! problem="$(user_key_problem "$ADMIN_USER")"; then
    fail "${problem} After step 4, the admin user cannot log in without a key."
    fix_hint "On your computer: ssh-copy-id -i ~/.ssh/id_ed25519.pub ${ADMIN_USER}@<server> (chapter 01, step 3)"
    return 0
  fi
  n="$(key_count "$(user_home "$ADMIN_USER")/.ssh/authorized_keys")"
  if ((n >= 2)); then
    pass "The user ${ADMIN_USER} has ${n} SSH keys that sshd can use."
  else
    warn "The user ${ADMIN_USER} has only 1 SSH key. If you lose it, only the console of the provider is left. Add a second key (backup)."
    fix_hint "On your computer: ssh-copy-id -i ~/.ssh/<backup-key>.pub ${ADMIN_USER}@<server> (chapter 01, step 3)"
  fi
}

step_1() {
  STEP=1
  local rc=0 out="" n lists=""
  step_1_keys
  if [[ "$OS_FAMILY" == rhel ]]; then
    out="$(timeout 900 dnf -q check-update 2>/dev/null)" || rc=$?
    if ((rc == 0)); then
      pass "All packages are up to date (dnf check-update)."
    elif ((rc == 100)); then
      n="$(grep -cE '^[^[:space:]]+\.[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[^[:space:]]+' <<<"$out" || true)"
      fail "Updates are available for ${n} packages."
      fix_hint "dnf -y upgrade"
      want_fix "Install all updates (dnf -y upgrade)" fix_upgrade
    else
      warn "dnf check-update stopped with the exit code ${rc}. The script cannot find the updates."
      fix_hint "dnf check-update"
    fi
    # Fedora (dnf5): the command is "dnf needs-restarting" from the package dnf5-plugins.
    # AlmaLinux, Rocky Linux and RHEL (dnf4): the command needs-restarting from dnf-utils.
    local nr_cmd="needs-restarting" nr_pkg="dnf-utils" nr_ok=0
    if is_fedora; then
      nr_cmd="dnf needs-restarting" nr_pkg="dnf5-plugins"
      dnf needs-restarting --help >/dev/null 2>&1 && nr_ok=1
    else
      have needs-restarting && nr_ok=1
    fi
    if ((nr_ok)); then
      rc=0
      ${nr_cmd} -r >/dev/null 2>&1 || rc=$?
      case "$rc" in
        0) pass "No reboot is necessary (${nr_cmd} -r)." ;;
        1) warn "A reboot is necessary, for example after an update of the kernel."
           fix_hint "systemctl reboot" ;;
        *) warn "${nr_cmd} -r stopped with the exit code ${rc}."
           fix_hint "${nr_cmd} -r" ;;
      esac
    else
      info "The command ${nr_cmd} is not installed. The script cannot find if a reboot is necessary."
      fix_hint "dnf -y install ${nr_pkg}"
      want_fix "Install the package ${nr_pkg} (${nr_cmd})" pkg_install "$nr_pkg"
    fi
  else
    if ! compgen -G '/var/lib/apt/lists/*_Packages*' >/dev/null; then
      fail "There are no package lists. The script cannot count the updates."
      fix_hint "apt-get update && apt-get -y full-upgrade"
      want_fix "Update the package lists and install all updates (apt-get full-upgrade)" fix_upgrade
    else
      lists="$(find /var/lib/apt/lists -maxdepth 1 -name '*_Packages*' -printf '%T@\n' 2>/dev/null | sort -n | tail -n 1 | cut -d. -f1)"
      lists="$(date -u -d "@${lists:-0}" '+%Y-%m-%d %H:%M:%S')"
      out="$(apt-get -s full-upgrade 2>/dev/null || true)"
      n="$(grep -c '^Inst ' <<<"$out" || true)"
      if ((n == 0)); then
        pass "No updates in the package lists of ${lists} UTC. Run 'apt-get update' for new lists."
      else
        fail "Updates are available for ${n} packages (package lists of ${lists} UTC)."
        fix_hint "apt-get update && apt-get -y full-upgrade"
        want_fix "Update the package lists and install all updates (apt-get full-upgrade)" fix_upgrade
      fi
    fi
    if [[ -e /var/run/reboot-required ]]; then
      warn "A reboot is necessary: the file /var/run/reboot-required exists."
      fix_hint "systemctl reboot"
    else
      pass "No reboot is necessary (no file /var/run/reboot-required)."
    fi
  fi
}

# ---------------------------------------------------------------- step 2
fix_timezone() {
  if systemd_up && have timedatectl; then
    timedatectl set-timezone UTC
  else
    [[ -f /usr/share/zoneinfo/UTC ]] || { log "The file /usr/share/zoneinfo/UTC does not exist. Install the package tzdata."; return 1; }
    ln -sf ../usr/share/zoneinfo/UTC /etc/localtime
  fi
}

fix_time_service() {
  if [[ "$OS_FAMILY" == rhel ]]; then
    pkg_installed chrony || pkg_install chrony || return 1
    enable_now chronyd
  elif [[ "$OS_VERSION_ID" == 24.04 ]]; then
    if ! systemctl cat systemd-timesyncd.service >/dev/null 2>&1; then
      pkg_install systemd-timesyncd || return 1
    fi
    timedatectl set-ntp true || return 1
    sleep 3
    unit_active systemd-timesyncd || { log "The unit systemd-timesyncd is not active after the start. Examine: systemctl status systemd-timesyncd"; return 1; }
  else
    pkg_installed chrony || pkg_install chrony || return 1
    enable_now chrony
  fi
}

fix_hosts_line() {
  backup_file /etc/hosts || return 1
  printf '127.0.1.1  %s\n' "$1" >> /etc/hosts
}

step_2() {
  STEP=2
  local tz="" units=() active=() u sync="" hn="" fix=""
  case "$(user_password_state root)" in
    set) info "root has a password. The script cannot find if the provider knows it."
         fix_hint "passwd root"
         want_fix_tty "Set a new password for root (passwd root)" passwd root ;;
    locked) warn "root has no password. The console of the provider must have a password for root."
         fix_hint "passwd root"
         want_fix_tty "Set a new password for root (passwd root)" passwd root ;;
    empty) fail "The password of root is empty."
         fix_hint "passwd root"
         want_fix_tty "Set a new password for root (passwd root)" passwd root ;;
    *) warn "The script cannot read the password of root in /etc/shadow."
       fix_hint "passwd -S root" ;;
  esac

  if systemd_up && have timedatectl; then
    tz="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
  fi
  if [[ -z "$tz" ]]; then
    if [[ -e /etc/localtime ]]; then
      tz="$(readlink -f /etc/localtime)"
      if [[ "$tz" == */zoneinfo/* ]]; then tz="${tz#*/zoneinfo/}"; else tz="$(date +%Z)"; fi
    else
      tz=UTC
    fi
  fi
  case "$tz" in
    UTC|Etc/UTC|UCT|Etc/UCT|Universal|Etc/Universal|Zulu|Etc/Zulu) pass "The time zone is UTC (${tz})." ;;
    *) fail "The time zone is ${tz}, not UTC."
       fix_hint "timedatectl set-timezone UTC"
       want_fix "Set the time zone to UTC" fix_timezone ;;
  esac

  if systemd_up; then
    if [[ "$OS_FAMILY" == rhel ]]; then
      units=(chronyd systemd-timesyncd ntpd)
      fix="dnf -y install chrony && systemctl enable --now chronyd"
    else
      units=(chrony systemd-timesyncd ntpsec)
      if [[ "$OS_VERSION_ID" == 24.04 ]]; then fix="timedatectl set-ntp true"
      else fix="apt-get -y install chrony && systemctl enable --now chrony"; fi
    fi
    for u in "${units[@]}"; do
      unit_active "${u}.service" && active+=("$u")
    done
    if ((${#active[@]} == 0)); then
      fail "No time service is active."
      fix_hint "$fix"
      want_fix "Install and start the time service ($fix)" fix_time_service
    elif ((${#active[@]} > 1)); then
      warn "More than one time service is active: ${active[*]}. Use only one time service."
      fix_hint "systemctl disable --now <unit>"
    else
      sync="$(timedatectl show -p NTPSynchronized --value 2>/dev/null || true)"
      if [[ "$sync" == yes ]]; then
        pass "The time service ${active[0]} is active and the clock is synchronized."
      else
        warn "The time service ${active[0]} is active, but the clock is not synchronized. This can take some minutes."
        fix_hint "$(if [[ "${active[0]}" == systemd-timesyncd ]]; then echo "timedatectl timesync-status"; else echo "chronyc tracking"; fi)"
      fi
    fi
  else
    info "systemd does not operate. The script cannot examine the time service."
  fi

  hn="$(hostname 2>/dev/null || cat /proc/sys/kernel/hostname 2>/dev/null || true)"
  case "$hn" in
    ""|localhost|localhost.localdomain|localhost6|localhost6.localdomain6)
      warn "The host name is not set (${hn:-empty})."
      fix_hint "hostnamectl set-hostname <host-name>" ;;
    *)
      pass "The host name is ${hn}."
      if getent hosts "$hn" >/dev/null 2>&1; then
        pass "The server can resolve its host name ${hn}."
      else
        warn "The server cannot resolve its host name ${hn}."
        fix_hint "printf '127.0.1.1  ${hn}\\n' >> /etc/hosts"
        want_fix "Add the line '127.0.1.1  ${hn}' to /etc/hosts" fix_hosts_line "$hn"
      fi ;;
  esac
}

# ---------------------------------------------------------------- step 3
fix_ssh_dir() {
  local user="$1" home group
  home="$(user_home "$user")"
  group="$(id -gn "$user")"
  chown "${user}:${group}" "${home}/.ssh" || return 1
  chmod 0700 "${home}/.ssh" || return 1
  if [[ -f "${home}/.ssh/authorized_keys" ]]; then
    chown "${user}:${group}" "${home}/.ssh/authorized_keys" || return 1
    chmod 0600 "${home}/.ssh/authorized_keys" || return 1
  fi
  if have restorecon; then restorecon -R "${home}/.ssh"; fi
}

step_3() {
  STEP=3
  local members home perms hint hperm
  if have sudo; then
    pass "The command sudo is installed."
  else
    fail "The command sudo is not installed."
    fix_hint "$(install_cmd sudo)"
    want_fix "Install the package sudo" pkg_install sudo
  fi
  if [[ -z "$ADMIN_USER" ]]; then
    members="$(getent group "$ADMIN_GROUP" | cut -d: -f4 | tr ',' ' ' || true)"
    warn "No admin user is given. Members of the group ${ADMIN_GROUP}: ${members:-none}."
    fix_hint "Run the script again with --admin-user <name>."
    return 0
  fi
  if ! user_exists "$ADMIN_USER"; then
    fail "The user ${ADMIN_USER} does not exist."
    fix_hint "useradd -m -s /bin/bash -G ${ADMIN_GROUP} ${ADMIN_USER} && passwd ${ADMIN_USER}"
    want_fix "Make the user ${ADMIN_USER} in the group ${ADMIN_GROUP} (useradd)" \
      useradd -m -s /bin/bash -G "$ADMIN_GROUP" "$ADMIN_USER"
    want_fix_tty "Set the password of ${ADMIN_USER} (passwd ${ADMIN_USER})" passwd "$ADMIN_USER"
    return 0
  fi
  if user_in_admin_group "$ADMIN_USER"; then
    pass "The user ${ADMIN_USER} is in the group ${ADMIN_GROUP}."
  else
    fail "The user ${ADMIN_USER} is not in the group ${ADMIN_GROUP}."
    fix_hint "usermod -aG ${ADMIN_GROUP} ${ADMIN_USER}"
    want_fix "Add ${ADMIN_USER} to the group ${ADMIN_GROUP}" usermod -aG "$ADMIN_GROUP" "$ADMIN_USER"
  fi
  if [[ "$(user_password_state "$ADMIN_USER")" == set ]]; then
    pass "The user ${ADMIN_USER} has a password."
  else
    fail "The user ${ADMIN_USER} has no password. sudo asks for the password of the user."
    fix_hint "passwd ${ADMIN_USER}"
    want_fix_tty "Set the password of ${ADMIN_USER} (passwd ${ADMIN_USER})" passwd "$ADMIN_USER"
  fi
  home="$(user_home "$ADMIN_USER")"
  if user_has_key "$ADMIN_USER"; then
    pass "The user ${ADMIN_USER} has an SSH key in ${home}/.ssh/authorized_keys."
  else
    fail "The user ${ADMIN_USER} has no SSH key in ${home}/.ssh/authorized_keys."
    fix_hint "On your computer: ssh-copy-id -i ~/.ssh/id_ed25519.pub ${ADMIN_USER}@<server> (chapter 01, step 3)"
  fi
  if [[ -d "${home}/.ssh" ]]; then
    perms="$(stat -c '%U %a' "${home}/.ssh")"
    [[ -f "${home}/.ssh/authorized_keys" ]] && perms+=" $(stat -c '%U %a' "${home}/.ssh/authorized_keys")"
    if [[ "$perms" == "${ADMIN_USER} 700" || "$perms" == "${ADMIN_USER} 700 ${ADMIN_USER} 600" ]]; then
      pass "The owner and the mode of ${home}/.ssh are correct."
    else
      warn "The owner or the mode of ${home}/.ssh is not correct (owner and mode: ${perms})."
      hint="chown ${ADMIN_USER}: ${home}/.ssh && chmod 0700 ${home}/.ssh"
      [[ -f "${home}/.ssh/authorized_keys" ]] \
        && hint+=" && chown ${ADMIN_USER}: ${home}/.ssh/authorized_keys && chmod 0600 ${home}/.ssh/authorized_keys"
      have restorecon && hint+=" && restorecon -R ${home}/.ssh"
      fix_hint "$hint"
      want_fix "Set the owner ${ADMIN_USER} and the modes 0700 and 0600 on ${home}/.ssh" fix_ssh_dir "$ADMIN_USER"
    fi
  fi
  # StrictModes of sshd: the group and other users must not write to the home directory.
  if [[ -d "$home" ]]; then
    hperm="$(stat -L -c '%a' "$home")"
    if (( 8#$hperm & 8#022 )); then
      warn "The group or other users can write to ${home} (mode ${hperm}). sshd refuses the SSH key of ${ADMIN_USER} (StrictModes)."
      fix_hint "chmod go-w ${home}"
      want_fix "Remove the write permission of the group and other users from ${home}" chmod go-w "$home"
    else
      pass "The group and other users cannot write to ${home} (mode ${hperm})."
    fi
  fi
  info "Make sure that ${ADMIN_USER} can log in with the key and can use sudo. The script cannot do this test."
  fix_hint "On your computer: ssh -o PasswordAuthentication=no ${ADMIN_USER}@<server>, then: sudo -v"
}

# ---------------------------------------------------------------- step 4
SSHD_CONF=/etc/ssh/sshd_config.d/01-hardening.conf
CLOUD_CFG=/etc/cloud/cloud.cfg.d/99-hardening.cfg
SSHD_DUMP=""
# The keys of sshd -T can be in mixed case (OpenSSH 10.5). k is in lower case.
sshd_value() { awk -v k="$1" 'tolower($1) == k {print $2; exit}' <<<"$SSHD_DUMP"; }

# sshd_port_elsewhere: true if a file of the SSH server that is not SSHD_CONF has a Port line.
# If no file has a Port line, sshd uses the port 22.
sshd_port_elsewhere() {
  local f
  for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
    [[ -f "$f" && "$f" != "$SSHD_CONF" ]] || continue
    grep -Eiq '^[[:space:]]*Port[[:space:]]' "$f" && return 0
  done
  return 1
}

# conf_ports <content>: the ports of the Port lines in the content of SSHD_CONF, one on each line.
conf_ports() { awk 'tolower($1) == "port" {print $2}' <<<"$1"; }

# effective_ports <content>: the ports that sshd uses for SSHD_CONF with this content.
# No Port line here and in the other files: sshd uses the port 22.
effective_ports() {
  local ports
  ports="$(conf_ports "$1")"
  if [[ -z "$ports" ]] && ! sshd_port_elsewhere; then ports=22; fi
  printf '%s\n' "$ports"
}

# listen_ports <content>: the ports that sshd opens for SSHD_CONF with this content.
# The Port lines of all files add up. No Port line in any file: sshd uses the port 22.
listen_ports() {
  local f ports
  ports="$(conf_ports "$1")"
  for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
    [[ -f "$f" && "$f" != "$SSHD_CONF" ]] || continue
    ports+=$'\n'"$(awk 'tolower($1) == "port" {print $2}' "$f")"
  done
  ports="$(awk 'NF && !seen[$0]++' <<<"$ports")"
  [[ -n "$ports" ]] || ports=22
  printf '%s\n' "$ports"
}

# sshd_conf_content: the content of SSHD_CONF. The users in AllowUsers are the admin user and
# the users of the file now. Without --ssh-port, the Port lines of the file now stay.
# With --ssh-port 22, the script removes the Port lines.
# With a different --ssh-port: if the file has a Port line for the port, the Port lines stay.
# If not (a move to the new port), the script adds the port and keeps the ports of the file.
# If the file has no Port line and no other file has one, the script also keeps 'Port 22'.
# Thus the SSH session stays possible on the old port. Remove the old port yourself after
# a login on the new port operates (chapter 01, step 4).
sshd_conf_content() {
  local users ports="" old=""
  users="$( { echo "$ADMIN_USER"
              [[ -f "$SSHD_CONF" ]] && awk 'tolower($1) == "allowusers" {for (i = 2; i <= NF; i++) print $i}' "$SSHD_CONF"
            } | awk 'NF && !seen[$0]++' | paste -sd ' ' -)"
  [[ -f "$SSHD_CONF" ]] && old="$(cat "$SSHD_CONF")"
  ports="$(conf_ports "$old")"
  if ((SSH_PORT_SET)) && [[ "$SSH_PORT" == 22 ]]; then
    ports=""
  elif ((SSH_PORT_SET)) && ! grep -qx "$SSH_PORT" <<<"$ports"; then
    ports="$(effective_ports "$old")"$'\n'"${SSH_PORT}"
  fi
  printf '%s\n' "PermitRootLogin no" "PasswordAuthentication no" "KbdInteractiveAuthentication no" \
    "MaxAuthTries 4" "AllowUsers ${users}"
  for p in $ports; do printf 'Port %s\n' "$p"; done
}

# sshd_has_include: true if /etc/ssh/sshd_config reads the files /etc/ssh/sshd_config.d/*.conf.
# Without this line, the file SSHD_CONF has no effect.
sshd_has_include() {
  grep -Eiq '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config\.d/\*\.conf' /etc/ssh/sshd_config 2>/dev/null
}

# ssh_change_refused: print the reason if step 4 must not change the SSH server.
# The script does not add the Include line itself: the line also activates all other
# files in /etc/ssh/sshd_config.d/ and changes which values sshd uses first.
# 'sshd -t' does not find that problem. The admin must examine these files first.
ssh_change_refused() {
  local problem=""
  if ! sshd_has_include; then
    echo "/etc/ssh/sshd_config does not read /etc/ssh/sshd_config.d/*.conf. Without this line, ${SSHD_CONF} has no effect. Add the line 'Include /etc/ssh/sshd_config.d/*.conf' yourself (manual work)."
  elif [[ -z "$ADMIN_USER" ]]; then echo "No admin user is given. Use --admin-user <name>."
  elif ! user_exists "$ADMIN_USER"; then echo "The user ${ADMIN_USER} does not exist. Do step 3 first."
  elif ! problem="$(user_key_problem "$ADMIN_USER")"; then echo "${problem} Do step 3 first."
  elif [[ "$(stat -c '%a' "$(user_home "$ADMIN_USER")/.ssh" 2>/dev/null || true)" != 700 ]]; then
    echo "The mode of ~/.ssh of ${ADMIN_USER} is not 0700. Do step 3 first."
  elif ! user_in_admin_group "$ADMIN_USER"; then echo "The user ${ADMIN_USER} is not in the group ${ADMIN_GROUP}. Do step 3 first."
  elif [[ "$(user_password_state "$ADMIN_USER")" != set ]]; then echo "The user ${ADMIN_USER} has no password. sudo asks for it. Do step 3 first."
  fi
}

reload_sshd() {
  local port_changed="$1"
  if ! systemd_up; then
    log "systemd does not operate. Start or reload sshd yourself."
    return 0
  fi
  if [[ "$OS_FAMILY" == ubuntu && "$port_changed" == yes ]] && [[ "$(unit_state ssh.socket)" == enabled ]]; then
    systemctl daemon-reload || return 1
    systemctl restart ssh.socket || return 1
  fi
  if unit_active "$SSH_UNIT"; then
    systemctl reload "$SSH_UNIT"
  elif [[ "$OS_FAMILY" == ubuntu ]] && unit_active ssh.socket; then
    log "The unit ssh.socket is active. The subsequent SSH connection uses the new configuration."
  else
    log "The unit ${SSH_UNIT} is not active. Start it with: systemctl start ${SSH_UNIT}"
  fi
}

# ssh_port_ready <port>: true if sshd can open the port and the firewall permits it.
# SELinux on (RHEL family): the port must have the type ssh_port_t (not necessary for 22).
# Firewall active: the rules must permit the port. Logs the problem.
ssh_port_ready() {
  local p="$1"
  if [[ "$p" != 22 && "$OS_FAMILY" == rhel ]] && selinux_on && ! ssh_port_labeled "$p"; then
    log "The port ${p} does not have the SELinux type ssh_port_t. sshd cannot open it."
    return 1
  fi
  if fw_active && ! firewall_port_allowed "$p"; then
    log "The firewall $(pick firewalld ufw) is active, and its rules do not permit the port ${p}/tcp."
    return 1
  fi
}

# SSHD_WEAK_AWK: awk functions for one line of a sshd file. parse() sets K (key, lower case),
# KO (key as written) and V (value); it accepts "Key value", "Key=value" and "Key = value".
# weak() is 1 if the line weakens a value of step 4.
SSHD_WEAK_AWK='
function parse(line,   a) {
  K = ""; KO = ""; V = ""
  sub(/^[ \t]+/, "", line)
  if (line == "" || line ~ /^#/) return
  sub(/[ \t]*=[ \t]*|[ \t]+/, " ", line)
  split(line, a, " ")
  KO = a[1]; K = tolower(a[1]); V = a[2]
}
function weak() {
  if (K == "permitrootlogin" && tolower(V) != "no") return 1
  if (K ~ /^(passwordauthentication|kbdinteractiveauthentication|challengeresponseauthentication)$/ && tolower(V) == "yes") return 1
  if (K == "maxauthtries" && (V + 0) > 4) return 1
  return 0
}'

# sshd_early_conflicts: print "<file><TAB><key><TAB><value>" for each line in a file that sorts
# before SSHD_CONF and weakens a value of step 4. sshd uses the first value of a key. Thus
# such a file wins over SSHD_CONF (for example 00-allow-pass.conf with PasswordAuthentication yes).
# Only the lines before the first Match block count.
sshd_early_conflicts() {
  local LC_ALL=C dir me f
  dir="$(dirname "$SSHD_CONF")"
  me="$(basename "$SSHD_CONF")"
  while IFS= read -r f; do
    [[ "$f" < "$me" ]] || continue
    awk -v f="${dir}/${f}" "$SSHD_WEAK_AWK"'
      { parse($0) }
      K == "match" { exit }
      weak() { printf "%s\t%s\t%s\n", f, KO, V }
    ' "${dir}/${f}" 2>/dev/null || true
  done < <(find "$dir" -maxdepth 1 -name '*.conf' -printf '%f\n' 2>/dev/null | sort)
}

# sshd_early_files: the files of sshd_early_conflicts, one on each line.
sshd_early_files() { sshd_early_conflicts | awk -F '\t' '!seen[$1]++ {print $1}'; }

# sshd_disable_weak <file> <stamp>: put "#" before each weak line of <file> (before the first
# Match block). All other lines stay, for example Port and ListenAddress.
sshd_disable_weak() {
  local f="$1" stamp="$2" out
  out="$(awk -v tag="# immediate.sh ${stamp} UTC, step 4: " "$SSHD_WEAK_AWK"'
    { parse($0) }
    K == "match" { m = 1 }
    !m && weak() { print tag $0; next }
    { print }
  ' "$f")" || return 1
  # cat > keeps the owner, the mode and the SELinux label of the file.
  printf '%s\n' "$out" > "$f"
}

# pkg_owns <file>: true if a package owns the file.
pkg_owns() {
  if [[ "$OS_FAMILY" == ubuntu ]]; then dpkg -S "$1" >/dev/null 2>&1
  else rpm -qf "$1" >/dev/null 2>&1; fi
}

# sshd_values_ok: true if 'sshd -T' gives the values of step 4.
sshd_values_ok() {
  local dump
  dump="$(sshd -T 2>/dev/null)" || return 1
  awk '
    tolower($1) == "permitrootlogin" && $2 != "no" { bad = 1 }
    tolower($1) == "passwordauthentication" && $2 != "no" { bad = 1 }
    tolower($1) == "kbdinteractiveauthentication" && $2 != "no" { bad = 1 }
    tolower($1) == "maxauthtries" && ($2 + 0) > 4 { bad = 1 }
    END { exit bad }
  ' <<<"$dump"
}

# restore_early_files <file.bak> ...: put back the files that fix_sshd_conf changed.
restore_early_files() {
  local b rc=0
  for b in "$@"; do
    if cat "$b" > "${b%.*.bak}"; then log "The script put back ${b%.*.bak}."
    else log "ERROR: the script cannot put back ${b%.*.bak}. Do this now: cat ${b} > ${b%.*.bak}" >&2; rc=1; fi
  done
  return "$rc"
}

# restore_sshd_conf <copy> <had file: 0|1>: put back SSHD_CONF after a failed change.
restore_sshd_conf() {
  local bak="$1" had="$2"
  if [[ -n "$bak" ]]; then
    if mv -f "$bak" "$SSHD_CONF"; then
      log "The script put back the old file ${SSHD_CONF}."
      return 0
    fi
  elif ((had == 0)); then
    if rm -f "$SSHD_CONF"; then
      log "The script removed the new file ${SSHD_CONF}."
      return 0
    fi
  else
    return 0
  fi
  local cmd="rm -f ${SSHD_CONF}"
  [[ -z "$bak" ]] || cmd="mv -f ${bak} ${SSHD_CONF}"
  log "ERROR: the script cannot put back the old file ${SSHD_CONF}. Do not close the SSH session." >&2
  log "ERROR: do this now: ${cmd} && sshd -t" >&2
  return 1
}

fix_sshd_conf() {
  local content old="" bak="" had=0 port_changed=no reason p old_eff new_eff f stamp
  local -a early=() moved=()
  # Examine the conditions again: the changes before this change can fail.
  reason="$(ssh_change_refused)"
  if [[ -n "$reason" ]]; then
    log "The script does not change the SSH server. ${reason}"
    return 1
  fi
  mapfile -t early < <(sshd_early_files)
  for f in "${early[@]}"; do
    if pkg_owns "$f"; then
      log "The script does not write ${SSHD_CONF}. The file ${f} comes first and weakens the values of step 4, and a package owns it. Put '#' before these settings in ${f} yourself (manual work)."
      return 1
    fi
  done
  content="$(sshd_conf_content)"
  if [[ -f "$SSHD_CONF" ]]; then had=1; old="$(cat "$SSHD_CONF")"; fi
  [[ "$(conf_ports "$old")" == "$(conf_ports "$content")" ]] || port_changed=yes
  if [[ "$port_changed" == yes ]]; then
    # Each port that sshd opens after the change, and not before, must be ready.
    # If not, the SSH server can stop to accept connections.
    old_eff="$(listen_ports "$old")"
    new_eff="$(listen_ports "$content")"
    for p in $new_eff; do
      grep -qx "$p" <<<"$old_eff" && continue
      if ! ssh_port_ready "$p"; then
        log "The script does not write ${SSHD_CONF}. Do the SELinux change and the firewall change for the port ${p} first (step 4 and step 6). Then run the script again."
        return 1
      fi
    done
  fi
  if ((had)) && [[ "$old" != "$content" ]]; then
    bak="${SSHD_CONF}.$(utc_stamp).bak"
    cp -p "$SSHD_CONF" "$bak" || { log "The script cannot write the copy ${bak}. ${SSHD_CONF} did not change."; return 1; }
    log "Wrote a copy of ${SSHD_CONF}: ${bak}"
  fi
  if ! (umask 077; printf '%s\n' "$content" > "$SSHD_CONF") || ! chmod 0600 "$SSHD_CONF"; then
    log "The script cannot write ${SSHD_CONF}."
    restore_sshd_conf "$bak" "$had"
    return 1
  fi
  log "Wrote ${SSHD_CONF}."
  # In a file that comes first, the weak lines get a "#". The copy <file>.<stamp>.bak stays
  # (sshd reads only *.conf). The other lines of the file stay, for example Port.
  stamp="$(utc_stamp)"
  for f in "${early[@]}"; do
    if ! cp -p "$f" "${f}.${stamp}.bak"; then
      log "The script cannot copy ${f}."
      restore_early_files "${moved[@]}"
      restore_sshd_conf "$bak" "$had"
      return 1
    fi
    moved+=("${f}.${stamp}.bak")
    if ! sshd_disable_weak "$f" "$stamp"; then
      log "The script cannot change ${f}."
      restore_early_files "${moved[@]}"
      restore_sshd_conf "$bak" "$had"
      return 1
    fi
    log "Put '#' before the weak lines of ${f}. It came before ${SSHD_CONF}. Copy: ${f}.${stamp}.bak"
  done
  if [[ "$OS_FAMILY" == ubuntu && ! -d /run/sshd ]] && ! mkdir -p /run/sshd; then
    log "The script cannot make the directory /run/sshd."
    restore_early_files "${moved[@]}"
    restore_sshd_conf "$bak" "$had"
    return 1
  fi
  if ! sshd -t; then
    log "'sshd -t' found an error. The SSH server did not change."
    restore_early_files "${moved[@]}"
    restore_sshd_conf "$bak" "$had"
    return 1
  fi
  # The values must be in effect. Else the change is not done, and the old state comes back.
  if ! sshd_values_ok; then
    log "'sshd -T' does not give the values of ${SSHD_CONF}. A different setting comes first (for example in /etc/ssh/sshd_config before its Include line). The SSH server did not change."
    restore_early_files "${moved[@]}"
    restore_sshd_conf "$bak" "$had"
    return 1
  fi
  if grep -qx 22 <<<"$(effective_ports "$content")" && ((SSH_PORT_SET)) && [[ "$SSH_PORT" != 22 ]]; then
    log "sshd uses the port ${SSH_PORT} and also the port 22. Log in on the port ${SSH_PORT} from a new terminal. Then remove the line 'Port 22' from ${SSHD_CONF} yourself (chapter 01, step 4)."
  fi
  reload_sshd "$port_changed"
}

fix_ssh_port_label() {
  pkg_installed policycoreutils-python-utils || pkg_install policycoreutils-python-utils || return 1
  semanage port -a -t ssh_port_t -p tcp "$1" || semanage port -m -t ssh_port_t -p tcp "$1"
}

ssh_port_labeled() {
  local line
  line="$(semanage port -l 2>/dev/null | awk '$1 == "ssh_port_t" && $2 == "tcp"' || true)"
  [[ "$line" =~ [[:space:],]${1}(,|$) ]]
}

step_4() {
  STEP=4
  local ok=1 out="" v users u reason mode early
  if ! have sshd; then
    info "sshd is not installed. This step does not apply. The script does not install an SSH server."
    fix_hint "Only if SSH is necessary: $(install_cmd openssh-server), then do this step again before you start sshd."
    return 0
  fi
  if [[ "$OS_FAMILY" == rhel ]] && systemd_up && ! unit_active sshd && ! unit_active sshd.socket; then
    info "sshd is installed, but it is not active (sshd.service: $(unit_state sshd)). The script examines the configuration. The script does not start sshd."
    fix_hint "Only if SSH is necessary: complete steps 3 and 4, then: systemctl enable --now sshd"
  fi
  if sshd_has_include; then
    pass "/etc/ssh/sshd_config reads the files /etc/ssh/sshd_config.d/*.conf."
  else
    fail "/etc/ssh/sshd_config does not read the files /etc/ssh/sshd_config.d/*.conf. ${SSHD_CONF} has no effect without it."
    fix_hint "Manual work: examine the files in /etc/ssh/sshd_config.d/. Then add the line 'Include /etc/ssh/sshd_config.d/*.conf' at the top of /etc/ssh/sshd_config, and run 'sshd -t'. The script does not write ${SSHD_CONF} before you do this."
    ok=0
  fi
  if [[ "$OS_FAMILY" == ubuntu && ! -d /run/sshd ]]; then
    warn "The directory /run/sshd does not exist. 'sshd -T' and 'sshd -t' stop without it."
    fix_hint "mkdir -p /run/sshd"
    want_fix "Make the directory /run/sshd" mkdir -p /run/sshd
  fi
  SSHD_DUMP=""
  if out="$(sshd -T 2>&1)"; then
    SSHD_DUMP="$out"
    v="$(sshd_value permitrootlogin)"
    if [[ "$v" == no ]]; then pass "PermitRootLogin is no."
    else fail "PermitRootLogin is ${v:-unknown}. root can log in through SSH."; ok=0; fi
    v="$(sshd_value passwordauthentication)"
    if [[ "$v" == no ]]; then pass "PasswordAuthentication is no."
    else fail "PasswordAuthentication is ${v:-unknown}. A password login through SSH is possible."; ok=0; fi
    v="$(sshd_value kbdinteractiveauthentication)"
    if [[ "$v" == no ]]; then pass "KbdInteractiveAuthentication is no."
    else fail "KbdInteractiveAuthentication is ${v:-unknown}."; ok=0; fi
    v="$(sshd_value maxauthtries)"
    if [[ "$v" =~ ^[0-9]+$ ]] && ((v <= 4)); then pass "MaxAuthTries is ${v}."
    else fail "MaxAuthTries is ${v:-unknown}. Use 4."; ok=0; fi
    users="$(sshd_allowed_users | paste -sd ' ' -)"
    if [[ -n "$ADMIN_USER" ]]; then
      if [[ " ${users} " == *" ${ADMIN_USER} "* ]]; then pass "AllowUsers contains ${ADMIN_USER} (AllowUsers: ${users})."
      else fail "AllowUsers does not contain ${ADMIN_USER} (AllowUsers: ${users:-not set})."; ok=0; fi
    elif u="$(ssh_access_problem)"; then
      pass "AllowUsers contains ${u}, with an SSH key and in the group ${ADMIN_GROUP} (AllowUsers: ${users})."
    else
      fail "$u"; ok=0
    fi
    if ((SSH_PORT_SET)); then
      if [[ " $(sshd_ports | paste -sd ' ' -) " == *" ${SSH_PORT} "* ]]; then
        pass "sshd uses the port ${SSH_PORT}."
        # After a move to a new port, the script keeps the old port (for example 22).
        v="$(sshd_ports | grep -vx "$SSH_PORT" | paste -sd ' ' - || true)"
        if [[ -n "$v" ]]; then
          info "sshd also uses these ports: ${v}. Remove them only after a login on the port ${SSH_PORT} operates."
          fix_hint "Manual work: log in with 'ssh -p ${SSH_PORT}' from a new terminal. Then remove the lines 'Port ${v// /, Port }' from ${SSHD_CONF} (or from the file that has them), and run: sshd -t && systemctl reload ${SSH_UNIT} (chapter 01, step 4)."
        fi
      else fail "sshd does not use the port ${SSH_PORT} (ports: $(sshd_ports | paste -sd ' ' -))."; ok=0; fi
    fi
    ((ok)) || fix_hint "Write ${SSHD_CONF} (chapter 01, step 4), then: sshd -t && systemctl reload ${SSH_UNIT}"
    # sshd uses the first value of a key. A file that sorts before SSHD_CONF wins.
    while IFS= read -r v; do
      [[ -n "$v" ]] || continue
      fail "The file ${v} comes before $(basename "$SSHD_CONF") and weakens its values: $(sshd_early_conflicts | awk -F '\t' -v f="$v" '$1 == f {printf "%s%s %s", sep, $2, $3; sep = ", "}')."
      if pkg_owns "$v"; then
        fix_hint "Manual work: a package owns this file. Put '#' before these settings, then: sshd -t && systemctl reload ${SSH_UNIT}"
      else
        fix_hint "With --apply --admin-user <name>, the script puts '#' before these lines and keeps a copy ${v}.<stamp>.bak. Or put '#' before them yourself, then: sshd -t && systemctl reload ${SSH_UNIT}"
        early="${early:+${early}, }${v}"
      fi
      ok=0
    done < <(sshd_early_files)
  else
    fail "'sshd -T' stopped with an error: $(sed -n 1p <<<"$out")"
    fix_hint "sshd -t"
    ok=0
  fi
  if ((SSH_PORT_SET)) && [[ "$SSH_PORT" != 22 ]]; then
    ((SSH_PORT < 1024)) || { warn "The SSH port ${SSH_PORT} is not below 1024. Any user can open a port above 1023."; fix_hint "Use a port below 1024."; }
    if [[ "$OS_FAMILY" == rhel ]] && selinux_on; then
      if ssh_port_labeled "$SSH_PORT"; then
        pass "The port ${SSH_PORT} has the SELinux type ssh_port_t."
      else
        fail "The port ${SSH_PORT} does not have the SELinux type ssh_port_t. sshd cannot open it."
        fix_hint "dnf -y install policycoreutils-python-utils && semanage port -a -t ssh_port_t -p tcp ${SSH_PORT}"
        ok=0
      fi
    fi
  fi
  if [[ -f "$SSHD_CONF" ]]; then
    mode="$(stat -c '%a' "$SSHD_CONF")"
    if [[ "$mode" == 600 ]]; then pass "The mode of ${SSHD_CONF} is 0600."
    else warn "The mode of ${SSHD_CONF} is ${mode}, not 0600."; fix_hint "chmod 0600 ${SSHD_CONF}"
         want_fix "Set the mode 0600 on ${SSHD_CONF}" chmod 0600 "$SSHD_CONF"; fi
  fi
  if [[ -d /etc/cloud/cloud.cfg.d ]]; then
    if grep -qx 'ssh_pwauth: false' "$CLOUD_CFG" 2>/dev/null && grep -qx 'disable_root: true' "$CLOUD_CFG" 2>/dev/null; then
      pass "${CLOUD_CFG} stops the password login and the root login of cloud-init."
    else
      fail "${CLOUD_CFG} does not contain 'ssh_pwauth: false' and 'disable_root: true'. cloud-init can set the password login to on again."
      fix_hint "printf 'ssh_pwauth: false\\ndisable_root: true\\n' > ${CLOUD_CFG}"
      want_fix "Write ${CLOUD_CFG}" write_file "$CLOUD_CFG" 0644 $'ssh_pwauth: false\ndisable_root: true'
    fi
  fi
  if ((APPLY)) && ((ok == 0)); then
    reason="$(ssh_change_refused)"
    if [[ -n "$reason" ]]; then
      log "Step 4: the script does not change the SSH server. ${reason}"
      return 0
    fi
    # fix_sshd_conf does not write a new port if these changes are not done.
    if ((SSH_PORT_SET)); then
      if [[ "$SSH_PORT" != 22 && "$OS_FAMILY" == rhel ]] && selinux_on && ! ssh_port_labeled "$SSH_PORT"; then
        want_fix "Give the port ${SSH_PORT} the SELinux type ssh_port_t (semanage)" fix_ssh_port_label "$SSH_PORT"
      fi
      if fw_active && ! firewall_port_allowed "$SSH_PORT"; then
        want_fix "Open the port ${SSH_PORT}/tcp in the firewall" fw_allow_port "$SSH_PORT"
      fi
    fi
    want_fix "Write ${SSHD_CONF} (AllowUsers ${ADMIN_USER})${early:+, put '#' before the weak lines of ${early}}, test it with 'sshd -t' and load it" fix_sshd_conf
  fi
}

# ---------------------------------------------------------------- step 5
step_5() {
  STEP=5
  local uid0 login=() keyinfo=() n f name uid home shell rules
  n="$(key_count /root/.ssh/authorized_keys)"
  if ((${n:-0} > 0)); then
    warn "root has ${n} SSH keys in /root/.ssh/authorized_keys. Remove each key that you do not know."
    fix_hint "Manual work: edit /root/.ssh/authorized_keys."
  else
    pass "root has no SSH keys."
  fi
  uid0="$(getent passwd | awk -F: '$3 == 0 && $1 != "root" {print $1}' | paste -sd ' ' - || true)"
  if [[ -n "$uid0" ]]; then
    fail "These users have the user ID 0, as root: ${uid0}."
    fix_hint "Manual work: remove each of these users, or give it a different user ID."
  else
    pass "Only root has the user ID 0."
  fi
  while IFS=: read -r name _ uid _ _ home shell; do
    [[ "$uid" =~ ^[0-9]+$ ]] || continue
    ((uid >= 1000 && uid != 65534)) || continue
    f="${home}/.ssh/authorized_keys"
    n="$(key_count "$f")"
    ((${n:-0} > 0)) && keyinfo+=("${name}: ${n}")
    [[ "$name" == "$ADMIN_USER" ]] && continue
    case "$shell" in */nologin|*/false|"") ;; *) login+=("$name") ;; esac
  done < <(getent passwd || true)
  if ((${#login[@]} > 0)); then
    warn "These users can log in: ${login[*]}. Remove each user that you do not use."
    fix_hint "userdel -r <user>"
  else
    pass "No other user with a user ID of 1000 or more can log in."
  fi
  if ((${#keyinfo[@]} > 0)); then
    info "Number of SSH keys of the users: ${keyinfo[*]}. Make sure that you know each key."
    fix_hint "Manual work: edit ~<user>/.ssh/authorized_keys."
  fi
  rules="$(grep -rsE '^[^#]*NOPASSWD' /etc/sudoers /etc/sudoers.d 2>/dev/null | cut -d: -f1 | sort -u | paste -sd ' ' - || true)"
  if [[ -n "$rules" ]]; then
    warn "These files have sudo rules with NOPASSWD: ${rules}. First make sure that the user has a password."
    fix_hint "visudo -f <file> (remove each rule with NOPASSWD)"
  else
    pass "No sudo rule has NOPASSWD."
  fi
  if systemd_up; then
    n="$(systemctl list-units --type=service --state=running --no-legend --plain 2>/dev/null | wc -l)"
    info "${n} services operate. Remove the agents for monitoring or backup that you do not use."
    fix_hint "systemctl list-units --type=service --state=running"
  else
    info "systemd does not operate. The script cannot examine the services."
  fi
}

# ---------------------------------------------------------------- step 6
fw_allow_port() {
  local p="$1"
  if [[ "$OS_FAMILY" == rhel ]]; then
    if firewall-cmd --state >/dev/null 2>&1; then
      if [[ "$p" == 22 ]]; then firewall-cmd --permanent --add-service=ssh || return 1
      else firewall-cmd --permanent --add-port="${p}/tcp" || return 1; fi
      firewall-cmd --reload
    elif [[ "$p" == 22 ]]; then
      firewall-offline-cmd --add-service=ssh
    else
      firewall-offline-cmd --add-port="${p}/tcp"
    fi
  elif [[ "$p" == 22 ]] && ufw app info OpenSSH >/dev/null 2>&1; then
    ufw allow OpenSSH
  else
    ufw allow "${p}/tcp"
  fi
}

fw_enable() {
  if ! ssh_rules_ok; then
    log "The script does not start the firewall."
    return 1
  fi
  if [[ "$OS_FAMILY" == rhel ]]; then
    enable_now firewalld
  else
    ufw --force enable
  fi
}

# The firewall permits only SSH and the ports of tailoring/firewall.allow. One standard for all servers.
FW_ALLOW_FILE="${TAILORING_SRC_DIR}/firewall.allow"

# fw_allow_list: the entries of FW_ALLOW_FILE ("<port>/tcp" or "<port>/udp"), one on each line.
# A line that is not valid gives "BAD <line>". No file: no entries.
fw_allow_list() {
  local line
  local -A seen=()
  [[ -f "$FW_ALLOW_FILE" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="${line//[[:space:]]/}"
    [[ -n "$line" ]] || continue
    if [[ "$line" =~ ^([1-9][0-9]{0,4})/(tcp|udp)$ ]] && ((BASH_REMATCH[1] <= 65535)); then
      [[ -n "${seen[$line]:-}" ]] || { seen[$line]=1; echo "$line"; }
    else
      echo "BAD ${line}"
    fi
  done < "$FW_ALLOW_FILE"
}
fw_allow_bad() { fw_allow_list | sed -n 's/^BAD //p' | paste -sd ' ' -; }
fw_allow_ok()  { fw_allow_list | grep -v '^BAD ' || true; }

# fw_ssh_ports: ssh_ports_wanted, or 22 if that list is empty. The script never removes SSH.
fw_ssh_ports() {
  local p
  p="$(ssh_ports_wanted)"
  if [[ -n "$p" ]]; then echo "$p"; else echo 22; fi
}

# fw_zone_items <services|ports|protocols|source-ports|forward-ports|rich-rules>: the permanent
# items of the default zone of firewalld. The firewall does not have to be active.
fw_zone_items() {
  local zone
  if firewall-cmd --state >/dev/null 2>&1; then
    zone="$(firewall-cmd --get-default-zone)" || return 1
    firewall-cmd --permanent --zone="$zone" "--list-${1}"
  else
    have firewall-offline-cmd || return 1
    zone="$(firewall-offline-cmd --get-default-zone)" || return 1
    firewall-offline-cmd --zone="$zone" "--list-${1}"
  fi
}

# fw_extra_items: the items of the default zone that are not SSH and not in FW_ALLOW_FILE,
# as "<service|port|protocol|source-port> <item>". firewalld only.
fw_extra_items() {
  local p it ssh_svc=0
  local -A keep=()
  for p in $(fw_ssh_ports); do
    [[ "$p" == 22 ]] && ssh_svc=1
    keep["${p}/tcp"]=1
  done
  for it in $(fw_allow_ok); do keep["$it"]=1; done
  for it in $(fw_zone_items services 2>/dev/null); do
    [[ "$it" == ssh ]] && ((ssh_svc)) && continue
    echo "service ${it}"
  done
  for it in $(fw_zone_items ports 2>/dev/null); do
    [[ -n "${keep[$it]:-}" ]] || echo "port ${it}"
  done
  for it in $(fw_zone_items protocols 2>/dev/null); do echo "protocol ${it}"; done
  for it in $(fw_zone_items source-ports 2>/dev/null); do echo "source-port ${it}"; done
}

# ufw_is_ssh_rule <rule>: true if the line of 'ufw show added' permits an SSH port.
ufw_is_ssh_rule() {
  local p
  for p in $(fw_ssh_ports); do
    if grep -Eq "^ufw (allow|limit)( .*)? (port )?${p}(/tcp)?( .*)?\$" <<<"$1"; then return 0; fi
    if [[ "$p" == 22 ]] && grep -Eq '^ufw (allow|limit)( .*)? (OpenSSH|ssh)( .*)?$' <<<"$1"; then return 0; fi
  done
  return 1
}

# ufw_rule_core <rule>: the rule without "ufw " and without the comment at the end.
ufw_rule_core() { sed -E "s/^ufw //; s/ comment '.*'\$//" <<<"$1"; }

# ufw_rule_simple <core>: true if the rule has no port list, no port range and no
# characters that the shell interprets. The script removes only such rules.
ufw_rule_simple() { [[ "$1" != *[,:\'\"\`\$\;\\\&\|\<\>\(\)]* ]]; }

# ufw_rule_matches <core> <port>/<proto>: true if the rule permits this port from any address.
ufw_rule_matches() {
  local port="${2%/*}" proto="${2#*/}"
  [[ "$1" =~ ^(allow|limit)(\ in)?\ ${port}/${proto}$ ]] \
    || [[ "$1" =~ ^(allow|limit)(\ in)?\ proto\ ${proto}\ from\ any\ to\ any\ port\ ${port}$ ]] \
    || [[ "$1" =~ ^(allow|limit)(\ in)?\ from\ any\ to\ any\ port\ ${port}\ proto\ ${proto}$ ]]
}

# ufw_rule_is_allowed <core>: true if the rule permits one entry of FW_ALLOW_FILE.
ufw_rule_is_allowed() {
  local it
  for it in $(fw_allow_ok); do
    ufw_rule_matches "$1" "$it" && return 0
  done
  return 1
}

# ufw_extra_rules [all|simple|odd]: the incoming allow and limit rules of ufw that are not SSH
# and not in FW_ALLOW_FILE. simple: the rules that the script can remove. odd: the other rules
# (port lists, port ranges, special characters); you examine them by hand.
ufw_extra_rules() {
  local which="${1:-all}" rule core
  local -a rules=()
  mapfile -t rules < <(ufw show added 2>/dev/null || true)
  for rule in "${rules[@]}"; do
    [[ "$rule" =~ ^ufw\ (allow|limit)\  ]] || continue
    # Outgoing rules and the loopback rules of CIS (allow in on lo) open no port to the network.
    [[ "$rule" =~ \ out\  || "$rule" =~ \ (in\ )?on\ lo( |$) ]] && continue
    core="$(ufw_rule_core "$rule")"
    if ! ufw_rule_simple "$core"; then
      [[ "$which" == simple ]] || echo "$core"
      continue
    fi
    ufw_is_ssh_rule "$rule" && continue
    ufw_rule_is_allowed "$core" && continue
    [[ "$which" == odd ]] || echo "$core"
  done
}

# fw_missing_allowed: the entries of FW_ALLOW_FILE that the firewall does not permit.
fw_missing_allowed() {
  local it ports="" rule ok
  local -a rules=()
  if [[ "$OS_FAMILY" == rhel ]]; then
    ports=" $(fw_zone_items ports 2>/dev/null | tr '\n' ' ') "
    for it in $(fw_allow_ok); do [[ "$ports" == *" ${it} "* ]] || echo "$it"; done
  else
    mapfile -t rules < <(ufw show added 2>/dev/null || true)
    for it in $(fw_allow_ok); do
      ok=0
      for rule in "${rules[@]}"; do
        [[ "$rule" =~ ^ufw\ (allow|limit)\  ]] || continue
        ufw_rule_matches "$(ufw_rule_core "$rule")" "$it" && ok=1
      done
      ((ok)) || echo "$it"
    done
  fi
}

# fw_restrict: the firewall permits only SSH and the ports of FW_ALLOW_FILE. First it adds the
# ports of the file, then it removes the other items. It never removes an SSH rule. Before and
# after the change, it makes sure that the rules permit SSH.
fw_restrict() {
  local it kind rule zone bad online=0
  local -a cmd=() del=() items=()
  if ! ssh_rules_ok; then
    log "The rules do not permit SSH now. The script does not change the firewall. First do the change for the SSH rules of step 6."
    return 1
  fi
  bad="$(fw_allow_bad)"
  if [[ -n "$bad" ]]; then
    log "${FW_ALLOW_FILE} has lines that are not valid: ${bad}. Write <port>/tcp or <port>/udp. The script does not change the firewall."
    return 1
  fi
  if [[ "$OS_FAMILY" == rhel ]]; then
    if firewall-cmd --state >/dev/null 2>&1; then
      online=1
      zone="$(firewall-cmd --get-default-zone)" || return 1
      cmd=(firewall-cmd --permanent --zone="$zone")
    else
      zone="$(firewall-offline-cmd --get-default-zone)" || return 1
      cmd=(firewall-offline-cmd --zone="$zone")
    fi
    for it in $(fw_missing_allowed); do
      "${cmd[@]}" --add-port="$it" || return 1
      log "Added the port ${it} (${FW_ALLOW_FILE}) to the zone ${zone}."
    done
    mapfile -t items < <(fw_extra_items)
    for it in "${items[@]}"; do
      [[ -n "$it" ]] || continue
      kind="${it%% *}" it="${it#* }"
      # firewall-offline-cmd: only the services use the option --remove-service-from-zone.
      if ((online == 0)) && [[ "$kind" == service ]]; then
        "${cmd[@]}" "--remove-service-from-zone=${it}" || return 1
      else
        "${cmd[@]}" "--remove-${kind}=${it}" || return 1
      fi
      log "Removed the ${kind} ${it} from the zone ${zone}."
    done
    # The permanent rules must permit SSH before the reload makes them active.
    if ! ssh_rules_ok; then
      log "ERROR: the permanent rules do not permit SSH after the change. The script did not reload firewalld. Examine: firewall-cmd --permanent --list-all"
      return 1
    fi
    if ((online)); then firewall-cmd --reload || return 1; fi
  else
    for it in $(fw_missing_allowed); do
      ufw allow "$it" || return 1
      log "Added the rule 'allow ${it}' (${FW_ALLOW_FILE})."
    done
    mapfile -t items < <(ufw_extra_rules simple)
    for rule in "${items[@]}"; do
      [[ -n "$rule" ]] || continue
      del=()
      read -ra del <<<"$rule"
      ufw --force delete "${del[@]}" || return 1
      log "Removed the rule '${rule}'."
    done
    if [[ -n "$(ufw_extra_rules odd)" ]]; then
      log "These rules have port lists, port ranges or special characters. Examine and remove them by hand (ufw delete <rule>): $(ufw_extra_rules odd | paste -sd ';' -)"
    fi
    if ! ssh_rules_ok; then
      log "ERROR: after the change, the rules do not permit SSH. Do not close the SSH session. Examine: ufw status verbose"
      return 1
    fi
  fi
}

# fw_set_zone <zone>: permit SSH in the zone, then make it the default zone of firewalld.
fw_set_zone() {
  local z="$1" p cmd=(firewall-offline-cmd)
  if ! sshd_dump_ok; then
    log "The script does not change the default zone."
    return 1
  fi
  firewall-cmd --state >/dev/null 2>&1 && cmd=(firewall-cmd --permanent)
  for p in $(ssh_ports_wanted); do
    if [[ "$p" == 22 ]]; then "${cmd[@]}" --zone="$z" --add-service=ssh || return 1
    else "${cmd[@]}" --zone="$z" --add-port="${p}/tcp" || return 1; fi
  done
  if firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd --reload || return 1
    firewall-cmd --set-default-zone="$z"
  else
    firewall-offline-cmd --set-default-zone="$z"
  fi
}

# fw_ufw_defaults: deny incoming, allow outgoing. If ufw is active, the new default applies
# at once. Thus the script first makes sure that the rules permit each SSH port.
fw_ufw_defaults() {
  if fw_active && ! ssh_rules_ok; then
    log "ufw is active. The script does not set the default 'deny incoming'."
    return 1
  fi
  ufw default deny incoming && ufw default allow outgoing
}

# fw_ufw_ipv6: set IPV6=yes in /etc/default/ufw. If the file has no line IPV6=, add the line.
fw_ufw_ipv6() {
  local f=/etc/default/ufw
  [[ -f "$f" ]] || { log "The file ${f} does not exist."; return 1; }
  backup_file "$f" || return 1
  if grep -q '^IPV6=' "$f"; then
    sed -i 's/^IPV6=.*/IPV6=yes/' "$f" || return 1
  else
    printf 'IPV6=yes\n' >> "$f" || return 1
  fi
  grep -qx 'IPV6=yes' "$f" || { log "The file ${f} does not contain the line IPV6=yes after the change."; return 1; }
  # An active ufw applies the change after a reload.
  if fw_active; then ufw reload || return 1; fi
}

step_6() {
  STEP=6
  local p installed=1 services="" zone="" in_pol="" out_pol="" ports="" ranges="" ufw_defaults=0
  if [[ "$OS_FAMILY" == rhel ]]; then
    if ! have firewall-cmd; then
      installed=0
      fail "firewalld is not installed."
      fix_hint "dnf -y install firewalld"
      want_fix "Install the package firewalld" pkg_install firewalld
    fi
  elif ! have ufw; then
    installed=0
    fail "ufw is not installed."
    fix_hint "apt-get -y install ufw"
    want_fix "Install the package ufw" pkg_install ufw
  fi
  if [[ "$OS_FAMILY" == ubuntu ]]; then
    if ((installed)); then
      if grep -qx 'IPV6=yes' /etc/default/ufw 2>/dev/null; then
        pass "ufw makes rules for IPv6 (IPV6=yes)."
      else
        fail "The file /etc/default/ufw does not contain IPV6=yes. ufw makes no rules for IPv6."
        fix_hint "sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw"
        want_fix "Set IPV6=yes in /etc/default/ufw" fw_ufw_ipv6
      fi
      in_pol="$(sed -n 's/^DEFAULT_INPUT_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null || true)"
      out_pol="$(sed -n 's/^DEFAULT_OUTPUT_POLICY="\(.*\)"/\1/p' /etc/default/ufw 2>/dev/null || true)"
    fi
    if [[ "$in_pol" =~ ^(DROP|REJECT)$ && "$out_pol" == ACCEPT ]]; then
      pass "The default of ufw is: deny (incoming), allow (outgoing)."
    else
      fail "The default of ufw is not: deny (incoming), allow (outgoing)."
      fix_hint "ufw default deny incoming && ufw default allow outgoing"
      ufw_defaults=1
    fi
  fi
  have sshd || ((SSH_PORT_SET)) || info "sshd is not installed. The script does not examine the firewall rules for SSH."
  for p in $(ssh_ports_wanted); do
    if ((installed)) && firewall_port_allowed "$p"; then
      pass "The rules of the firewall permit SSH on the port ${p}."
    else
      fail "The rules of the firewall do not permit SSH on the port ${p}."
      if [[ "$OS_FAMILY" == rhel ]]; then
        if [[ "$p" == 22 ]]; then fix_hint "firewall-cmd --permanent --add-service=ssh && firewall-cmd --reload (if firewalld is not active: firewall-offline-cmd --add-service=ssh)"
        else fix_hint "firewall-cmd --permanent --add-port=${p}/tcp && firewall-cmd --reload (if firewalld is not active: firewall-offline-cmd --add-port=${p}/tcp)"; fi
      elif [[ "$p" == 22 ]]; then fix_hint "ufw allow OpenSSH"
      else fix_hint "ufw allow ${p}/tcp"; fi
      want_fix "Permit SSH on the port ${p} in the firewall" fw_allow_port "$p"
    fi
  done
  # The changes of the SSH rules come first. fw_ufw_defaults examines them before the change.
  ((ufw_defaults == 0)) || want_fix "Set the default of ufw: deny incoming, allow outgoing" fw_ufw_defaults
  if fw_active; then
    pass "The firewall $(pick firewalld ufw) is active."
  else
    fail "The firewall $(pick firewalld ufw) is not active."
    fix_hint "$(pick "systemctl enable --now firewalld" "ufw enable")"
    want_fix "Start the firewall $(pick firewalld ufw), after a test of the SSH rules" fw_enable
  fi
  if [[ "$OS_FAMILY" == rhel ]]; then
    if ((installed)); then
      if firewall-cmd --state >/dev/null 2>&1; then
        zone="$(firewall-cmd --get-default-zone 2>/dev/null || true)"
        services="$(firewall-cmd --permanent --zone="$zone" --list-services 2>/dev/null || true)"
        ports="$(firewall-cmd --permanent --zone="$zone" --list-ports 2>/dev/null || true)"
      elif have firewall-offline-cmd; then
        zone="$(firewall-offline-cmd --get-default-zone 2>/dev/null || true)"
        services="$(firewall-offline-cmd --zone="$zone" --list-services 2>/dev/null || true)"
        ports="$(firewall-offline-cmd --zone="$zone" --list-ports 2>/dev/null || true)"
      fi
    fi
    # The zone FedoraWorkstation of Fedora opens the ports 1025-65535 (TCP and UDP).
    ranges="$(tr ' ' '\n' <<<"$ports" | grep -E '^[0-9]+-[0-9]+/' | paste -sd ' ' - || true)"
    if [[ -n "$ranges" && "$zone" == FedoraWorkstation ]]; then
      warn "The zone ${zone} opens these port ranges: ${ranges}. Each service that listens on a port in a range is open to the network."
      fix_hint "firewall-cmd --info-zone=public, then: firewall-cmd --permanent --zone=public --add-service=ssh && firewall-cmd --reload && firewall-cmd --set-default-zone=public"
      want_fix "Make public the default zone of firewalld (with the SSH rules), in the place of ${zone}" fw_set_zone public
    fi
  fi
  step_6_only_ssh "$installed" "$zone"
}

# step_6_only_ssh <installed: 0|1> <zone>: the firewall permits only SSH and the ports of
# tailoring/firewall.allow. Everything else is removed (for example cockpit, dhcpv6-client, mdns).
step_6_only_ssh() {
  local installed="$1" zone="$2" bad extra="" absent="" fwd="" rich="" n=0
  bad="$(fw_allow_bad)"
  if [[ -n "$bad" ]]; then
    fail "${FW_ALLOW_FILE} has lines that are not valid: ${bad}."
    fix_hint "Write one port on each line: <port>/tcp or <port>/udp. Then run the script again."
    return 0
  fi
  if ((installed)); then
    if [[ "$OS_FAMILY" == rhel ]]; then
      extra="$(fw_extra_items | paste -sd ',' - | sed 's/,/, /g')"
      fwd="$(fw_zone_items forward-ports 2>/dev/null | paste -sd ' ' - || true)"
      rich="$(fw_zone_items rich-rules 2>/dev/null | grep -c . || true)"
    else
      extra="$(ufw_extra_rules all | paste -sd ';' - | sed 's/;/; /g')"
    fi
    absent="$(fw_missing_allowed | paste -sd ' ' -)"
  fi
  if [[ -n "$extra" ]]; then
    fail "The firewall permits more than SSH and the ports of $(basename "$FW_ALLOW_FILE"): ${extra}."
    n=1
  fi
  if [[ -n "$absent" ]]; then
    fail "The firewall does not permit these ports of $(basename "$FW_ALLOW_FILE"): ${absent}."
    n=1
  fi
  if ((installed)) && ((n == 0)); then
    pass "The firewall permits only SSH$(fw_allow_ok | paste -sd ' ' - | sed 's/^./ and the ports of firewall.allow: &/')."
  fi
  if ((n)) || ((installed == 0)); then
    ((n)) && fix_hint "$(pick "firewall-cmd --permanent --zone=${zone:-public} --remove-service=<name> / --remove-port=<port>/<proto>, then: firewall-cmd --reload" "ufw delete <rule>"). Add a port that must stay open to ${FW_ALLOW_FILE}."
    want_fix "Permit only SSH and the ports of ${FW_ALLOW_FILE} in the firewall" fw_restrict
  fi
  if [[ -n "$fwd" || "${rich:-0}" -gt 0 ]]; then
    info "The zone ${zone} has forward ports (${fwd:-none}) and ${rich:-0} rich rules, for example the redirects of chapter 04. The script does not change them."
    fix_hint "firewall-cmd --list-forward-ports; firewall-cmd --list-rich-rules"
  fi
}

# ---------------------------------------------------------------- step 7
# Cockpit runs on each server, but only on 127.0.0.1:9090. The firewall does not open 9090.
# Use it through an SSH tunnel: ssh -L 9090:127.0.0.1:9090 <admin>@<server>
COCKPIT_DROPIN=/etc/systemd/system/cockpit.socket.d/10-hardening.conf
COCKPIT_LISTEN="127.0.0.1:9090"
cockpit_dropin_content() { printf '[Socket]\nListenStream=\nListenStream=%s' "$COCKPIT_LISTEN"; }
cockpit_installed() { [[ -n "$(systemctl list-unit-files --no-legend cockpit.socket 2>/dev/null)" ]]; }
cockpit_listen()    { systemctl show -p Listen --value cockpit.socket 2>/dev/null | paste -sd ' ' -; }
# cockpit_sockets: the addresses on which a socket listens on port 9090 now (from ss).
cockpit_sockets()   { ss -Hltn 'sport = :9090' 2>/dev/null | awk '{print $4}' | sort -u | paste -sd ' ' -; }
# cockpit_local_ok: the unit uses only 127.0.0.1:9090, and if the unit is active, the real
# socket is 127.0.0.1:9090 and nothing more. After a daemon-reload with a new address, an active
# socket can show the new address but listen on the old address, or on no address.
cockpit_local_ok() {
  [[ "$(cockpit_listen)" == "${COCKPIT_LISTEN} (Stream)" ]] || return 1
  have ss || return 0
  unit_active cockpit.socket || return 0
  [[ "$(cockpit_sockets)" == "$COCKPIT_LISTEN" ]]
}

# fix_cockpit: install Cockpit if necessary, let it listen only on 127.0.0.1:9090, enable and start it.
fix_cockpit() {
  if ! cockpit_installed; then
    # The weak dependencies of cockpit include PackageKit (see step 8). Do not install them.
    if [[ "$OS_FAMILY" == rhel ]]; then
      dnf -y --setopt=install_weak_deps=False install cockpit || return 1
    else
      pkg_install cockpit || return 1
    fi
    systemctl daemon-reload || return 1
  fi
  if ! cockpit_installed; then
    log "The unit cockpit.socket does not exist after the installation of cockpit."
    return 1
  fi
  if [[ "$(cat "$COCKPIT_DROPIN" 2>/dev/null)" != "$(cockpit_dropin_content)" ]]; then
    mkdir -p "$(dirname "$COCKPIT_DROPIN")" || return 1
    write_file "$COCKPIT_DROPIN" 0644 "$(cockpit_dropin_content)" || return 1
    systemctl daemon-reload || return 1
  fi
  # A socket that is active keeps the old address until a restart.
  if unit_active cockpit.socket && ! cockpit_local_ok; then systemctl restart cockpit.socket || return 1; fi
  enable_now cockpit.socket || return 1
  if ! cockpit_local_ok; then
    log "cockpit.socket listens on '$(cockpit_listen)' (sockets now: $(cockpit_sockets)), not only on ${COCKPIT_LISTEN}. Examine: systemctl cat cockpit.socket"
    return 1
  fi
}

step_7_cockpit() {
  local n=0 listen
  if ! cockpit_installed; then
    fail "Cockpit is not installed."
    fix_hint "$(pick "dnf -y --setopt=install_weak_deps=False install cockpit" "apt-get -y install --no-install-recommends cockpit")"
    n=1
  else
    listen="$(cockpit_listen)"
    if cockpit_local_ok; then
      pass "cockpit.socket listens only on ${COCKPIT_LISTEN}."
    else
      fail "cockpit.socket must listen only on ${COCKPIT_LISTEN}. Unit: ${listen:-no address}. Sockets now: $(cockpit_sockets | grep . || echo none)."
      fix_hint "Write ${COCKPIT_DROPIN} (chapter 01, step 7), then: systemctl daemon-reload && systemctl restart cockpit.socket"
      n=1
    fi
    if [[ "$(unit_state cockpit.socket)" == enabled ]] && unit_active cockpit.socket; then
      pass "cockpit.socket is enabled and active."
    else
      fail "cockpit.socket is not enabled and active."
      fix_hint "systemctl enable --now cockpit.socket"
      n=1
    fi
  fi
  ((n == 0)) || want_fix "Install Cockpit if necessary, let it listen only on ${COCKPIT_LISTEN}, enable and start cockpit.socket" fix_cockpit
}

step_7() {
  STEP=7
  local group u st on=() n_on=0 listen="" mta="" pub="" ports p
  if systemd_up; then
    step_7_cockpit
    for group in "rpcbind.socket rpcbind.service" "avahi-daemon.socket avahi-daemon.service" \
                 "cups.socket cups.path cups.service"; do
      on=()
      for u in $group; do
        st="$(unit_state "$u")"
        if [[ "$st" == enabled || "$st" == enabled-runtime ]] || unit_active "$u"; then on+=("$u"); fi
      done
      ((${#on[@]} > 0)) || continue
      n_on=$((n_on + 1))
      if is_desktop && [[ "$group" == avahi* || "$group" == cups* ]]; then
        info "These units are enabled or active: ${on[*]}. This is a desktop: the script does not disable them. Disable them if you do not use printers or network discovery."
        fix_hint "systemctl disable --now ${on[*]}"
        continue
      elif [[ "$group" == rpcbind* ]]; then
        warn "These units are enabled or active: ${on[*]}. Do not disable rpcbind if the server uses NFS version 3."
      else
        warn "These units are enabled or active: ${on[*]}."
      fi
      fix_hint "systemctl disable --now ${on[*]}"
      want_fix "Stop and disable ${on[*]}" systemctl disable --now "${on[@]}"
    done
    ((n_on > 0)) || pass "No unit of rpcbind, avahi-daemon or cups is enabled or active."
  else
    info "systemd does not operate. The script cannot examine the units."
  fi
  if ! have ss; then
    info "The command ss is not installed. The script cannot examine the open ports."
    fix_hint "$(install_cmd "$(pick iproute iproute2)")"
    return 0
  fi
  listen="$(ss -Htuln 2>/dev/null | awk '{print $1, $5}' || true)"
  mta="$(awk '$1 == "tcp" {print $2}' <<<"$listen" | grep -E ':25$' | grep -Ev '^(127\.|\[::1\]|::1)' | paste -sd ' ' - || true)"
  if [[ -n "$mta" ]]; then
    warn "A mail server listens on a public address: ${mta}."
    fix_hint "systemctl disable --now postfix (or: postconf -e 'inet_interfaces = loopback-only' && systemctl restart postfix)"
    if systemd_up && unit_active postfix; then
      want_fix "Stop and disable postfix" systemctl disable --now postfix
    fi
  else
    pass "No mail server listens on a public address (port 25)."
  fi
  ports="$(sshd_ports | paste -sd ' ' -)"
  pub="$(grep -Ev ' (127\.[0-9.]+|\[::1\]|::1|\[::ffff:127\.[0-9.]+\])(%[^:]*)?:[0-9]+$' <<<"$listen" | awk 'NF' | sort -u || true)"
  for p in $ports; do pub="$(grep -Ev "^tcp .*:${p}\$" <<<"$pub" || true)"; done
  if [[ -n "$pub" ]]; then
    info "These sockets listen on addresses that are not loopback addresses: $(paste -sd ',' - <<<"$pub" | sed 's/,/, /g'). Make sure that you know each service."
    fix_hint "ss -tulpn"
  fi
}

# ---------------------------------------------------------------- step 8
# The settings of dnf-automatic. On Fedora (dnf5), the file /etc/dnf/automatic.conf does not
# exist after the installation, but dnf5 automatic reads it. Its settings have priority over
# /etc/dnf/dnf5-plugins/automatic.conf. The script makes it from the default file of dnf5.
DNF5_AUTOMATIC_DEFAULT=/usr/share/dnf5/dnf5-plugins/automatic.conf

fix_dnf_automatic_conf() {
  local f=/etc/dnf/automatic.conf
  if [[ ! -f "$f" ]] && is_fedora && [[ -f "$DNF5_AUTOMATIC_DEFAULT" ]]; then
    install -m 0644 "$DNF5_AUTOMATIC_DEFAULT" "$f" || return 1
    log "Wrote ${f}: a copy of ${DNF5_AUTOMATIC_DEFAULT}."
  fi
  [[ -f "$f" ]] || { log "The file ${f} does not exist. Install the package $(dnf_automatic_pkg)."; return 1; }
  backup_file "$f" || return 1
  sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
         -e 's/^apply_updates *=.*/apply_updates = yes/' "$f" || return 1
  if ! grep -qE '^upgrade_type *= *security' "$f" || ! grep -qE '^apply_updates *= *yes' "$f"; then
    log "The file ${f} has no line upgrade_type or apply_updates. Add the lines in the section [commands]."
    return 1
  fi
}

# Fedora (dnf5): the package dnf5-plugin-automatic and the timer dnf5-automatic.timer.
dnf_automatic_pkg() { if is_fedora; then echo dnf5-plugin-automatic; else echo dnf-automatic; fi; }
dnf_automatic_timer() { if is_fedora; then echo dnf5-automatic.timer; else echo dnf-automatic.timer; fi; }

apt_value() { apt-config dump "$1" 2>/dev/null | sed -n "s/^$1 \"\\(.*\\)\";\$/\\1/p" | sed -n 1p; }

step_8() {
  STEP=8
  local f=/etc/dnf/automatic.conf t st other=() pkg timer bad=fail
  local apt_file=/etc/apt/apt.conf.d/20auto-upgrades
  if [[ "$OS_FAMILY" == rhel ]]; then
    pkg="$(dnf_automatic_pkg)"
    timer="$(dnf_automatic_timer)"
    if is_desktop; then
      # On a desktop, GNOME Software (PackageKit) can download the updates and install them
      # at the subsequent reboot. The script does not change it. Use one of the two.
      bad=warn
      info "This is a desktop. GNOME Software (PackageKit) can install updates at a reboot (offline updates). Use one method: dnf-automatic, or the settings of GNOME Software."
      fix_hint "Manual work: examine the automatic updates in the preferences of GNOME Software."
    fi
    if pkg_installed "$pkg"; then
      pass "The package ${pkg} is installed."
    else
      "$bad" "The package ${pkg} is not installed."
      fix_hint "dnf -y install ${pkg}"
      want_fix "Install the package ${pkg}" pkg_install "$pkg"
    fi
    if grep -qE '^upgrade_type *= *security' "$f" 2>/dev/null && grep -qE '^apply_updates *= *yes' "$f" 2>/dev/null; then
      pass "${f} has upgrade_type = security and apply_updates = yes."
    else
      "$bad" "${f} does not have upgrade_type = security and apply_updates = yes."
      if is_fedora && [[ ! -f "$f" ]]; then
        fix_hint "cp ${DNF5_AUTOMATIC_DEFAULT} ${f}, then set upgrade_type = security and apply_updates = yes in ${f}"
      else
        fix_hint "sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' -e 's/^apply_updates *=.*/apply_updates = yes/' ${f}"
      fi
      want_fix "Set upgrade_type = security and apply_updates = yes in ${f}" fix_dnf_automatic_conf
    fi
    if systemd_up; then
      if [[ "$(unit_state "$timer")" == enabled ]] && unit_active "$timer"; then
        pass "The timer ${timer} is enabled and active."
      else
        "$bad" "The timer ${timer} is not enabled and active."
        fix_hint "systemctl enable --now ${timer}"
        want_fix "Enable and start ${timer}" enable_now "$timer"
      fi
      for t in dnf-automatic-install.timer dnf-automatic-download.timer dnf-automatic-notifyonly.timer; do
        st="$(unit_state "$t")"
        [[ "$st" == enabled ]] && other+=("$t")
      done
      if ((${#other[@]} > 0)); then
        warn "These timers are enabled: ${other[*]}. They override the settings of ${f}."
        fix_hint "systemctl disable --now ${other[*]}"
        want_fix "Stop and disable ${other[*]}" systemctl disable --now "${other[@]}"
      fi
    else
      info "systemd does not operate. The script cannot examine the timer ${timer}."
    fi
  else
    if pkg_installed unattended-upgrades; then
      pass "The package unattended-upgrades is installed."
    else
      fail "The package unattended-upgrades is not installed."
      fix_hint "apt-get -y install unattended-upgrades"
      want_fix "Install the package unattended-upgrades" pkg_install unattended-upgrades
    fi
    if [[ "$(apt_value APT::Periodic::Update-Package-Lists)" == 1 && "$(apt_value APT::Periodic::Unattended-Upgrade)" == 1 ]]; then
      pass "APT::Periodic::Update-Package-Lists and APT::Periodic::Unattended-Upgrade are \"1\"."
    else
      fail "APT::Periodic::Update-Package-Lists and APT::Periodic::Unattended-Upgrade are not both \"1\"."
      fix_hint "Write ${apt_file} (chapter 01, step 8)."
      want_fix "Write ${apt_file}" write_file "$apt_file" 0644 \
        $'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";'
    fi
    if systemd_up; then
      if [[ "$(unit_state apt-daily.timer)" == enabled && "$(unit_state apt-daily-upgrade.timer)" == enabled ]]; then
        pass "The timers apt-daily.timer and apt-daily-upgrade.timer are enabled."
      else
        fail "The timers apt-daily.timer and apt-daily-upgrade.timer are not both enabled."
        fix_hint "systemctl enable --now apt-daily.timer apt-daily-upgrade.timer"
        want_fix "Enable and start apt-daily.timer and apt-daily-upgrade.timer" \
          enable_now apt-daily.timer apt-daily-upgrade.timer
      fi
    else
      info "systemd does not operate. The script cannot examine the timers of apt."
    fi
  fi
}

# ---------------------------------------------------------------- step 9
fix_selinux_enforcing() {
  setenforce 1 || return 1
  backup_file /etc/selinux/config || return 1
  sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
}

fix_selinux_config() {
  backup_file /etc/selinux/config || return 1
  sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
}

fix_selinux_cmdline() {
  grubby --update-kernel ALL --remove-args selinux || return 1
  grubby --update-kernel ALL --remove-args enforcing || return 1
  need_reboot "the kernel command line changes at the subsequent boot. Run: systemctl reboot"
}

# fix_selinux_from_disabled: steps 1 to 4 of the procedure for "Disabled" in chapter 01.
fix_selinux_from_disabled() {
  pkg_install selinux-policy-targeted policycoreutils grubby || return 1
  if [[ -f /etc/selinux/config ]]; then
    backup_file /etc/selinux/config || return 1
    sed -i 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config || return 1
  fi
  grep -q '^SELINUX=permissive' /etc/selinux/config 2>/dev/null \
    || { log "/etc/selinux/config does not contain SELINUX=permissive. Correct the file."; return 1; }
  fix_selinux_cmdline || return 1
  touch /.autorelabel || return 1
  need_reboot "SELinux starts at the subsequent boot. Run: systemctl reboot. The relabel can take some minutes. Then run the script again."
}

# grub_selinux_args: the arguments selinux= and enforcing= of the default boot entry (grubby).
# The fixes above remove them. /proc/cmdline shows the change only after a reboot.
# Returns 1 if grubby cannot show the default boot entry: then the arguments are not known.
grub_selinux_args() {
  local info
  info="$(grubby --info=DEFAULT 2>/dev/null)" || return 1
  sed -n 's/^args=//p' <<<"$info" | grep -Eo '(selinux|enforcing)=[0-9]' | paste -sd ' ' - || true
}

# selinux_boot_pending: true if fix_selinux_from_disabled is done and only a reboot is necessary:
# /.autorelabel exists, /etc/selinux/config has SELINUX=permissive or enforcing, and the
# default boot entry has no argument selinux= or enforcing=.
selinux_boot_pending() {
  local cfg args
  [[ -e /.autorelabel ]] && have grubby || return 1
  cfg="$(sed -n 's/^SELINUX=//p' /etc/selinux/config 2>/dev/null | sed -n 1p || true)"
  [[ "$cfg" == permissive || "$cfg" == enforcing ]] || return 1
  args="$(grub_selinux_args)" || return 1
  [[ -z "$args" ]]
}

fix_apparmor() {
  pkg_installed apparmor || pkg_install apparmor || return 1
  enable_now apparmor
}

step_9() {
  STEP=9
  local mode cfg cmd gargs="" aa_ok=0
  if ((IN_CONTAINER)); then
    info "The script runs in a container. SELinux and AppArmor are functions of the host kernel. The script does not examine them."
    return 0
  fi
  if [[ "$OS_FAMILY" == rhel ]]; then
    if ! have getenforce; then
      fail "The command getenforce is not installed."
      fix_hint "dnf -y install policycoreutils"
      want_fix "Install the package policycoreutils" pkg_install policycoreutils
      return 0
    fi
    mode="$(getenforce 2>/dev/null || true)"
    cfg="$(sed -n 's/^SELINUX=//p' /etc/selinux/config 2>/dev/null | sed -n 1p || true)"
    cmd="$(grep -Eo '(selinux|enforcing)=[0-9]' /proc/cmdline 2>/dev/null | paste -sd ' ' - || true)"
    case "$mode" in
      Enforcing) pass "SELinux is Enforcing." ;;
      Permissive)
        fail "SELinux is Permissive."
        fix_hint "setenforce 1 && sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config"
        want_fix "Set SELinux to enforcing now and for the subsequent boots. First examine the refused actions: journalctl -b | grep -i 'avc:.*denied'" fix_selinux_enforcing ;;
      *)
        if selinux_boot_pending; then
          warn "SELinux is ${mode:-unknown}. The changes for SELinux are done (/.autorelabel, SELINUX=${cfg}, no argument selinux= in the boot entry). A reboot is necessary."
          fix_hint "systemctl reboot. The relabel can take some minutes. Then run the script again."
          return 0
        fi
        fail "SELinux is ${mode:-unknown}."
        fix_hint "Manual work: the procedure for 'Disabled' in chapter 01, step 9 (packages, SELINUX=permissive, grubby, /.autorelabel, reboot)."
        want_fix "Prepare SELinux for the first boot with labels (packages, SELINUX=permissive, grubby, /.autorelabel). Make a snapshot first" fix_selinux_from_disabled
        return 0 ;;
    esac
    if [[ "$cfg" == enforcing ]]; then
      pass "/etc/selinux/config has SELINUX=enforcing."
    elif [[ "$mode" == Enforcing ]]; then
      fail "/etc/selinux/config has SELINUX=${cfg:-unknown}. The subsequent boot does not use the mode enforcing."
      fix_hint "sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config"
      want_fix "Set SELINUX=enforcing in /etc/selinux/config" fix_selinux_config
    fi
    if [[ -n "$cmd" ]] && have grubby && gargs="$(grub_selinux_args)" && [[ -z "$gargs" ]]; then
      warn "The kernel command line has: ${cmd}. The default boot entry does not have these arguments. A reboot is necessary."
      fix_hint "systemctl reboot"
    elif [[ -n "$cmd" ]]; then
      fail "The kernel command line has: ${cmd}."
      fix_hint "grubby --update-kernel ALL --remove-args selinux && grubby --update-kernel ALL --remove-args enforcing"
      want_fix "Remove the arguments selinux and enforcing from the kernel command line (grubby)" fix_selinux_cmdline
    else
      pass "The kernel command line has no argument selinux= or enforcing=."
    fi
  else
    if have aa-enabled && [[ "$(aa-enabled 2>/dev/null || true)" == Yes ]]; then
      pass "AppArmor is enabled (aa-enabled: Yes)."
      aa_ok=1
    else
      fail "AppArmor is not enabled."
      if grep -qw 'apparmor=0' /proc/cmdline 2>/dev/null; then
        fix_hint "Manual work: remove apparmor=0 from GRUB_CMDLINE_LINUX and GRUB_CMDLINE_LINUX_DEFAULT in /etc/default/grub and in the files in /etc/default/grub.d/. Then run update-grub and reboot."
      else
        fix_hint "apt-get -y install apparmor && systemctl enable --now apparmor"
        systemd_up && want_fix "Install and start AppArmor" fix_apparmor
      fi
    fi
    if systemd_up; then
      if unit_active apparmor; then pass "The unit apparmor is active."
      else
        fail "The unit apparmor is not active."
        fix_hint "systemctl enable --now apparmor"
        # If AppArmor is not enabled, fix_apparmor above starts the unit.
        if ((aa_ok)); then want_fix "Enable and start the unit apparmor" enable_now apparmor; fi
      fi
    fi
  fi
}

# ---------------------------------------------------------------- step 10
JOURNAL_CONF=/etc/systemd/journald.conf.d/10-hardening.conf
fix_journal() {
  mkdir -p /etc/systemd/journald.conf.d || return 1
  write_file "$JOURNAL_CONF" 0644 $'[Journal]\nStorage=persistent\nSystemMaxUse=500M\nCompress=yes' || return 1
  if systemd_up; then
    systemctl restart systemd-journald
  else
    log "systemd does not operate. The script cannot restart systemd-journald."
  fi
}

# RHEL family and Fedora: the journal is the only log service (CIS rule
# ensure_journald_and_rsyslog_not_active_together). The package rsyslog stays installed.
fix_rsyslog_off() {
  if ! grep -qx 'Storage=persistent' "$JOURNAL_CONF" 2>/dev/null || [[ ! -d /var/log/journal ]]; then
    log "The journal is not persistent. The script does not stop rsyslog. First do the change for the journal."
    return 1
  fi
  systemctl disable --now rsyslog.service || return 1
  if unit_active rsyslog.service; then
    log "rsyslog is still active. Examine: systemctl status rsyslog"
    return 1
  fi
}

fix_swapfile() {
  local fstype avail
  [[ ! -e /swapfile ]] || { log "The file /swapfile exists. The script does not change it."; return 1; }
  fstype="$(findmnt -n -o FSTYPE -T / 2>/dev/null || true)"
  [[ "$fstype" == ext4 || "$fstype" == xfs ]] \
    || { log "The file system of / is ${fstype:-unknown}. The procedure is for ext4 and XFS only."; return 1; }
  avail="$(df -Pk / | awk 'NR == 2 {print $4}')"
  ((avail > 3 * 1024 * 1024)) || { log "The file system of / has less than 3 GB of free space."; return 1; }
  install -m 0600 /dev/null /swapfile || return 1
  dd if=/dev/zero of=/swapfile bs=1M count=2048 conv=notrunc status=progress || return 1
  mkswap /swapfile || return 1
  # SELinux: the file must have the label swapfile_t, else swapon fails.
  if selinux_on && have restorecon; then restorecon /swapfile || return 1; fi
  swapon /swapfile || return 1
  if ! grep -qE '^[[:space:]]*/swapfile[[:space:]]' /etc/fstab 2>/dev/null; then
    backup_file /etc/fstab || return 1
    # Add a newline first if the last line of the file has no newline.
    if [[ -s /etc/fstab && -n "$(tail -c 1 /etc/fstab)" ]]; then printf '\n' >> /etc/fstab || return 1; fi
    printf '/swapfile  none  swap  sw  0  0\n' >> /etc/fstab || return 1
    log "Added the line for /swapfile to /etc/fstab."
  fi
}

tmp_size() { if (($(mem_kib) < 1953125)); then echo 512M; else echo 2G; fi; }
tmp_line() { printf 'tmpfs  /tmp      tmpfs  rw,nosuid,nodev,noexec,relatime,mode=1777,size=%s  0  0' "$(tmp_size)"; }
SHM_LINE='tmpfs  /dev/shm  tmpfs  rw,nosuid,nodev,noexec,relatime                    0  0'

# fstab_opts <mount point>: "<type> <options>" of the last line in /etc/fstab for the mount point.
fstab_opts() {
  awk -v mp="$1" '$0 !~ /^[[:space:]]*#/ && $2 == mp {line = $3 " " $4} END {if (line != "") print line}' /etc/fstab 2>/dev/null || true
}
# has_opts "<type> <options>": the options have nosuid, nodev and noexec (all types).
has_opts() { local o=",${1#* },"; [[ "$o" == *,nosuid,* && "$o" == *,nodev,* && "$o" == *,noexec,* ]]; }
# opts_ok "<type> <options>": a tmpfs mount with nosuid, nodev and noexec.
opts_ok() { [[ "${1%% *}" == tmpfs ]] && has_opts "$1"; }
# fstab_other_type <mount point>: the types of the lines in /etc/fstab for the mount point
# that are not tmpfs (for example a disk partition). Empty if there is no such line.
fstab_other_type() {
  awk -v mp="$1" '$0 !~ /^[[:space:]]*#/ && $2 == mp && $3 != "tmpfs" {print $3}' /etc/fstab 2>/dev/null | sort -u | paste -sd ' ' - || true
}

# fix_fstab <mount point> <line>: put the line in /etc/fstab in the place of the lines for the
# mount point. If 'findmnt --verify' finds an error, put back the old file.
# The function does not remove a line that is not tmpfs (for example a disk partition).
fix_fstab() {
  local mp="$1" line="$2" f=/etc/fstab bak="" tmp other
  other="$(fstab_other_type "$mp")"
  if [[ -n "$other" ]]; then
    log "${f} has a line for ${mp} of the type ${other}, not tmpfs. The script does not remove it. Add nosuid,nodev,noexec to the options of that line."
    return 1
  fi
  if [[ -f "$f" ]]; then
    bak="${f}.$(utc_stamp).bak"
    cp -p "$f" "$bak" || return 1
    log "Wrote a copy of ${f}: ${bak}"
  fi
  tmp="$(mktemp /etc/.fstab.XXXXXX)" || return 1
  if [[ -f "$f" ]]; then
    awk -v mp="$mp" '$0 ~ /^[[:space:]]*#/ || $2 != mp' "$f" > "$tmp" || { rm -f "$tmp"; return 1; }
  fi
  printf '%s\n' "$line" >> "$tmp" || { rm -f "$tmp"; return 1; }
  chmod 0644 "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$f" || { rm -f "$tmp"; return 1; }
  if have restorecon; then restorecon "$f" || true; fi
  if ! findmnt --verify; then
    if [[ -n "$bak" ]]; then
      mv -f "$bak" "$f" || { log "'findmnt --verify' found an error, and the script cannot put back the old ${f}. Copy ${bak} to ${f} yourself."; return 1; }
    else
      rm -f "$f" || { log "'findmnt --verify' found an error, and the script cannot remove the new ${f}. Remove it yourself."; return 1; }
    fi
    log "'findmnt --verify' found an error. The script put back the old /etc/fstab."
    return 1
  fi
  log "Wrote the line for ${mp} in ${f}."
}

fix_shm() {
  fix_fstab /dev/shm "$SHM_LINE" || return 1
  if systemd_up; then systemctl daemon-reload || return 1; fi
  mount -o remount /dev/shm
}

# remount_tmp: apply the line for /tmp in /etc/fstab to the mount now, if possible.
# If /tmp is a tmpfs mount (for example tmp.mount on Fedora), 'mount -o remount /tmp' applies
# the options. If /tmp is not a tmpfs mount, or if the remount fails, only a reboot applies
# the line. The line in /etc/fstab is correct. Thus the change is done, not failed.
remount_tmp() {
  if systemd_up; then systemctl daemon-reload || true; fi
  if [[ "$(findmnt -n -o FSTYPE /tmp 2>/dev/null | sed -n 1p || true)" == tmpfs ]]; then
    if mount -o remount /tmp; then
      log "Applied the options to /tmp (mount -o remount /tmp)."
      return 0
    fi
    log "The command 'mount -o remount /tmp' failed. The line for /tmp in /etc/fstab is correct."
  fi
  need_reboot "the line for /tmp in /etc/fstab applies at the subsequent boot. Run: systemctl reboot"
}

fix_tmp() {
  fix_fstab /tmp "$(tmp_line)" || return 1
  remount_tmp
}

step_10() {
  STEP=10
  local mem swaps mp now fst other
  if grep -qx 'Storage=persistent' "$JOURNAL_CONF" 2>/dev/null && [[ -d /var/log/journal ]]; then
    pass "The journal is persistent (${JOURNAL_CONF} and /var/log/journal)."
  else
    fail "The journal is not persistent with a limit: ${JOURNAL_CONF} or /var/log/journal does not exist."
    fix_hint "Write ${JOURNAL_CONF} (chapter 01, step 10), then: systemctl restart systemd-journald"
    want_fix "Write ${JOURNAL_CONF} and restart systemd-journald" fix_journal
  fi

  # RHEL family and Fedora: the journal only. On Ubuntu, the CIS profile wants rsyslog (chapter 03).
  if [[ "$OS_FAMILY" == rhel ]] && systemd_up \
     && [[ -n "$(systemctl list-unit-files --no-legend rsyslog.service 2>/dev/null)" ]]; then
    if [[ "$(unit_state rsyslog.service)" == enabled ]] || unit_active rsyslog.service; then
      fail "rsyslog is enabled or active. The journal must be the only log service (CIS: ensure_journald_and_rsyslog_not_active_together)."
      fix_hint "Make sure that the journal is persistent, then: systemctl disable --now rsyslog"
      want_fix "Stop and disable rsyslog. The journal is the only log service" fix_rsyslog_off
    else
      pass "rsyslog is not enabled and not active. The journal is the only log service."
    fi
  fi

  if ((IN_CONTAINER)); then
    info "The script runs in a container. Swap is a function of the host. The script does not examine it."
  else
    mem="$(mem_kib)"
    swaps="$(swapon --show --noheadings 2>/dev/null || true)"
    if [[ -n "$swaps" ]]; then
      pass "The server has swap: $(awk '{print $1 " " $3}' <<<"$swaps" | paste -sd ',' - | sed 's/,/, /g')."
    elif ((mem < 3906250)); then
      fail "The server has no swap and less than 4 GB of memory."
      fix_hint "Make a swap file of 2 GB (chapter 01, step 10)."
      want_fix "Make the swap file /swapfile of 2 GB with dd, start it and add it to /etc/fstab" fix_swapfile
    else
      warn "The server has no swap. It has 4 GB of memory or more."
      fix_hint "Make a swap file of 2 GB (chapter 01, step 10)."
      want_fix "Make the swap file /swapfile of 2 GB with dd, start it and add it to /etc/fstab" fix_swapfile
    fi
  fi

  for mp in /tmp /dev/shm; do
    now="$(findmnt -n -o FSTYPE,OPTIONS "$mp" 2>/dev/null | sed -n 1p || true)"
    fst="$(fstab_opts "$mp")"
    other="$(fstab_other_type "$mp")"
    if [[ -n "$now" ]] && opts_ok "$now"; then
      pass "${mp} is a tmpfs mount with nosuid, nodev and noexec."
    elif [[ -n "$now" && "${now%% *}" != tmpfs ]] && has_opts "$now"; then
      # A separate partition with the three options is correct for CIS.
      pass "${mp} is a separate partition (${now%% *}) with nosuid, nodev and noexec."
    elif [[ -n "$fst" ]] && opts_ok "$fst" && [[ -z "$other" ]]; then
      if [[ "$mp" == /tmp ]]; then
        warn "/etc/fstab has the correct line for /tmp, but the mount is not active yet."
        if [[ "${now%% *}" == tmpfs ]]; then
          fix_hint "systemctl daemon-reload && mount -o remount /tmp (or: systemctl reboot)"
          want_fix "Apply the options to /tmp (mount -o remount /tmp). If the remount fails, a reboot applies them" remount_tmp
        else
          fix_hint "systemctl reboot"
        fi
      else
        warn "/etc/fstab has the correct line for /dev/shm, but the mount does not use it yet."
        fix_hint "systemctl daemon-reload && mount -o remount /dev/shm"
        want_fix "Apply the options to /dev/shm (mount -o remount /dev/shm)" mount -o remount /dev/shm
      fi
    elif [[ -n "$other" || ( -n "$now" && "${now%% *}" != tmpfs ) ]]; then
      # A separate partition (an active mount or a line in /etc/fstab that is not tmpfs).
      # The script does not change it: it does not remove a line of a partition.
      if [[ -n "$fst" && "${fst%% *}" != tmpfs ]] && has_opts "$fst"; then
        warn "/etc/fstab has a line for the partition ${mp} (${fst%% *}) with nosuid, nodev and noexec, but the mount does not use it yet (now: ${now:-no mount})."
        fix_hint "systemctl daemon-reload && mount -o remount ${mp} (or: systemctl reboot)"
      else
        fail "${mp} is a separate partition (${other:-${now%% *}}) without nosuid, nodev and noexec (now: ${now:-no mount})."
        fix_hint "Manual work: add nosuid,nodev,noexec to the options of the line for ${mp} in /etc/fstab. Then: findmnt --verify && systemctl daemon-reload && mount -o remount ${mp}"
      fi
    else
      fail "${mp} is not a tmpfs mount with nosuid, nodev and noexec (now: ${now:-no mount})."
      if [[ "$mp" == /tmp ]]; then
        fix_hint "Add to /etc/fstab: $(tmp_line); then: findmnt --verify && systemctl reboot"
        want_fix "Write the line for /tmp in /etc/fstab (size=$(tmp_size)). A remount (if /tmp is a tmpfs mount now) or a reboot applies it" fix_tmp
      else
        fix_hint "Add to /etc/fstab: ${SHM_LINE}; then: findmnt --verify && systemctl daemon-reload && mount -o remount /dev/shm"
        want_fix "Write the line for /dev/shm in /etc/fstab and apply it" fix_shm
      fi
    fi
  done
}

# ---------------------------------------------------------------- step 11
JAIL_LOCAL=/etc/fail2ban/jail.local
# jail_content: the content of jail.local. The line "port =" has the ports of the SSH server
# (ssh_ports_wanted: the ports of sshd now and the port of --ssh-port), if they are not only 22.
jail_content() {
  local ports
  ports="$(ssh_ports_wanted | sort -n -u | paste -sd ',' - || true)"
  printf '%s\n' "[DEFAULT]" "bantime = 1h" "findtime = 10m" "maxretry = 5" "" "[sshd]" "enabled = true" "backend = systemd"
  if [[ -n "$ports" && "$ports" != 22 ]]; then printf 'port = %s\n' "$ports"; fi
}

# epel_url: the package epel-release for RHEL (RHEL has no package epel-release in its repositories).
epel_url() { printf 'https://dl.fedoraproject.org/pub/epel/epel-release-latest-%s.noarch.rpm' "$OS_MAJOR"; }
# crb_repo: the repository CodeReady Builder of RHEL. EPEL needs it.
crb_repo() { printf 'codeready-builder-for-rhel-%s-%s-rpms' "$OS_MAJOR" "$(uname -m)"; }
epel_hint() {
  if [[ "$OS_ID" == rhel ]]; then
    printf 'subscription-manager repos --enable %s && dnf -y install %s && dnf -y install fail2ban' "$(crb_repo)" "$(epel_url)"
  else
    printf 'dnf -y install epel-release && dnf -y install fail2ban'
  fi
}

# fix_epel: install the repository EPEL. AlmaLinux and Rocky Linux have the package epel-release.
# RHEL: enable CodeReady Builder, then install epel-release from the URL of the Fedora Project.
# The CodeReady Builder repository has a different name on a cloud image with RHUI
# (for example codeready-builder-for-rhel-9-rhui-rpms). If subscription-manager cannot
# enable the repository, the script uses dnf: first the name of crb_repo, then each
# repository codeready-builder*-rpms that is not debug, source, beta, EUS, E4S, AUS or HTB.
fix_crb() {
  local ids id
  if have subscription-manager && subscription-manager repos --enable "$(crb_repo)"; then return 0; fi
  ids="$(dnf -q repolist --all 2>/dev/null \
    | awk '$1 ~ /^codeready-builder.*-rpms$/ && $1 !~ /(debug|source|beta|eus|e4s|aus|htb)/ {print $1}' || true)"
  if grep -qx "$(crb_repo)" <<<"$ids"; then ids="$(crb_repo)"; fi
  if [[ -z "$ids" ]]; then
    log "The script cannot find the repository CodeReady Builder. Register the server with Red Hat (subscription-manager register), or ask the provider for the name of the repository."
    return 1
  fi
  # On RHEL 9 and 10, 'dnf config-manager' is in the package dnf-plugins-core.
  pkg_installed dnf-plugins-core || pkg_install dnf-plugins-core || return 1
  for id in $ids; do
    dnf config-manager --set-enabled "$id" || return 1
    log "Enabled the repository ${id}."
  done
}

fix_epel() {
  if [[ "$OS_ID" == rhel ]]; then
    if ! fix_crb; then
      # A server that has EPEL already can often install fail2ban without CodeReady Builder.
      pkg_installed epel-release || return 1
      log "The script did not enable CodeReady Builder. EPEL is installed. The script continues."
    fi
    pkg_installed epel-release || pkg_install "$(epel_url)" || return 1
  else
    pkg_installed epel-release || pkg_install epel-release || return 1
  fi
}

fix_fail2ban_install() {
  if is_fedora; then
    # Fedora has fail2ban in its repositories. fail2ban-firewalld sets banaction = firewallcmd-rich-rules.
    pkg_install fail2ban
  elif [[ "$OS_FAMILY" == rhel ]]; then
    fix_epel || return 1
    pkg_install fail2ban
  else
    # The script installs without the recommended packages. Thus it names nftables and
    # python3-systemd (for backend = systemd) here.
    pkg_install fail2ban nftables python3-systemd
  fi
}

fix_fail2ban_start() {
  fail2ban-client -t || return 1
  systemctl enable fail2ban || return 1
  systemctl restart fail2ban || return 1
  sleep 3
  unit_active fail2ban || { log "The unit fail2ban is not active after the start. Examine: systemctl status fail2ban"; return 1; }
}

step_11() {
  STEP=11
  local installed=1
  if have fail2ban-client; then
    pass "fail2ban is installed."
  else
    installed=0
    fail "fail2ban is not installed."
    if is_fedora; then
      fix_hint "dnf -y install fail2ban"
      want_fix "Install fail2ban" fix_fail2ban_install
    else
      fix_hint "$(pick "$(epel_hint)" "apt-get -y install fail2ban")"
      if [[ "$OS_ID" == rhel ]]; then
        want_fix "Install fail2ban (with the repositories CodeReady Builder and EPEL)" fix_fail2ban_install
      else
        want_fix "Install fail2ban$(pick " (with the repository EPEL)" "")" fix_fail2ban_install
      fi
    fi
  fi
  if [[ -f "$JAIL_LOCAL" && "$(cat "$JAIL_LOCAL")" == "$(jail_content)" ]]; then
    pass "${JAIL_LOCAL} has the settings of chapter 01."
  else
    if [[ -f "$JAIL_LOCAL" ]]; then warn "${JAIL_LOCAL} is not equal to the settings of chapter 01."
    else fail "${JAIL_LOCAL} does not exist."; fi
    fix_hint "Write ${JAIL_LOCAL} (chapter 01, step 11)."
    want_fix "Write ${JAIL_LOCAL}" write_file "$JAIL_LOCAL" 0644 "$(jail_content)"
  fi
  if [[ "$OS_FAMILY" == rhel ]] && ! fw_active; then
    warn "firewalld is not active. fail2ban blocks addresses with rules in firewalld."
    fix_hint "Do step 6 first."
  fi
  if ! systemd_up; then
    info "systemd does not operate. The script cannot examine the service fail2ban."
  elif unit_active fail2ban && ((installed)) && fail2ban-client status sshd >/dev/null 2>&1; then
    pass "fail2ban is active, with the jail sshd."
  else
    fail "fail2ban is not active with the jail sshd."
    fix_hint "fail2ban-client -t && systemctl enable --now fail2ban"
    want_fix "Test the configuration (fail2ban-client -t) and start fail2ban" fix_fail2ban_start
  fi
}

# ---------------------------------------------------------------- main
run_steps() {
  local n
  for n in "${STEPS[@]}"; do
    case "$n" in
      0) step_0 ;; 1) step_1 ;; 2) step_2 ;; 3) step_3 ;; 4) step_4 ;; 5) step_5 ;;
      6) step_6 ;; 7) step_7 ;; 8) step_8 ;; 9) step_9 ;; 10) step_10 ;; 11) step_11 ;;
      *) ;;
    esac
    if ((APPLY)); then run_fixes; fi
  done
  if [[ -z "$ONLY" ]]; then
    STEP=11
    info "fail2ban is optional. The script examines it only with --only 11."
    fix_hint "$0 --only 11"
  fi
}

need_root
detect_os
detect_virt
log "immediate.sh: mode $( ((APPLY)) && echo apply || echo report). OS: ${OS_NAME}. Steps: ${STEPS[*]}."
run_steps
APPLIED=0
if ((APPLY)); then
  APPLIED=1
  msg="Changes: ${N_DONE} done, ${N_ERROR} failed, ${N_NOT_DONE} not done (no confirmation)."
  ((N_REBOOT == 0)) || msg+=" A reboot is necessary for ${N_REBOOT} of the done changes."
  log "$msg"
  log "The report after the changes:"
  APPLY=0
  N_PASS=0; N_WARN=0; N_FAIL=0; N_INFO=0
  run_steps
fi
log "Result: ${N_PASS} PASS, ${N_WARN} WARN, ${N_FAIL} FAIL, ${N_INFO} INFO."
rc=0
if ((N_FAIL > 0)); then
  log "Read the section of chapter 01 for each line FAIL. Then run the script again."
  rc=1
fi
if ((APPLIED)) && ((N_ERROR > 0)); then
  log "Changes that failed: ${N_ERROR}. Read the output of the changes above. Then run the script again."
  rc=1
fi
if ((APPLIED)) && ((N_REBOOT > 0)); then
  log "Changes that a reboot applies: ${N_REBOOT}. Reboot the server: systemctl reboot. The script does not reboot the server. Then run the script again."
fi
exit "$rc"
