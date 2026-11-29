#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# common.sh - values and functions that the scripts of the server hardening guide share.
#
# Do not run this file. The scripts immediate.sh, scan.sh and remediate.sh source it.
# The file changes nothing when a script sources it: it sets values and defines functions.
# The scripts are for a person who runs them as root on the VPS.
#
# Values that you can set in the environment:
#   HARDEN_DIR   Directory for the tailoring file, the reports and the fix scripts.
#                Default: /root/hardening. The scripts make it with the mode 0700.
#
# Usage: source "$(dirname "$0")/common.sh"

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
  case "${1:-}" in -h|--help) exit 0 ;; *) exit 2 ;; esac
fi

# ---------------------------------------------------------------- values
HARDEN_DIR="${HARDEN_DIR:-/root/hardening}"
# Directory of the guide: the parent of server/. The tailoring files are in tailoring/.
HARDEN_GUIDE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TAILORING_SRC_DIR="${HARDEN_GUIDE_DIR}/tailoring"
TAILORING_FILE="${HARDEN_DIR}/tailoring.xml"

# SCAP Security Guide (ComplianceAsCode/content). AlmaLinux, Rocky Linux and RHEL have it as a
# package. Ubuntu 24.04 has no package with the content for 24.04, so scan.sh downloads the
# upstream release. The version and the SHA-512 of the zip file are fixed here.
# The SHA-512 comes from the file scap-security-guide-<version>.zip.sha512 of the same release.
SSG_VERSION=0.1.82
SSG_ZIP_NAME="scap-security-guide-${SSG_VERSION}.zip"
SSG_ZIP_URL="https://github.com/ComplianceAsCode/content/releases/download/v${SSG_VERSION}/${SSG_ZIP_NAME}"
SSG_ZIP_SHA512=1caea418f0a5aaef7025e1655ca45a80942ea87ee832b943644ba6f9991b14a6ac5b35dddcd04b754e1fc8fbdee7b7f394507d24b123e821cca0354dc4e03cfd
SSG_CONTENT_DIR=/usr/share/xml/scap/ssg/content
SSG_ID_PREFIX=xccdf_org.ssgproject.content
# Ubuntu versions for which the upstream release has a CIS Level 1 Server profile that this guide uses.
SSG_UBUNTU_VERSIONS="24.04"
# Fedora Linux: immediate.sh operates on these versions and on higher versions.
# The guide has no CIS scan for Fedora (see cis_content).
FEDORA_MIN=44
FEDORA_TESTED="44 45"

# detect_os sets these values.
OS_ID=""            # ID of /etc/os-release, for example almalinux or ubuntu
OS_VERSION_ID=""    # VERSION_ID, for example 9.8 or 24.04
OS_MAJOR=""         # first number of VERSION_ID
OS_NAME=""          # PRETTY_NAME
OS_FAMILY=""        # rhel or ubuntu (Fedora Linux is in the family rhel)
OS_VARIANT_ID=""    # VARIANT_ID, for example server or workstation (Fedora). Empty on most OS.
ADMIN_GROUP=""      # group that lets a user use sudo: wheel (rhel) or sudo (ubuntu)
SSH_UNIT=""         # systemd unit of the SSH server: sshd (rhel) or ssh (ubuntu)
# cis_content sets these values.
CIS_AVAILABLE=no    # yes if a CIS Level 1 Server profile is available for this OS
BASE_PROFILE=""     # ID of the CIS Level 1 Server profile
DS_FILE=""          # datastream file
# build_tailoring sets this value.
TAILORED_PROFILE=""
TAILORING_SKIPPED=0

# ---------------------------------------------------------------- output
utc_now()   { date -u '+%Y-%m-%d %H:%M:%S'; }
utc_stamp() { date -u '+%Y-%m-%d_%H-%M-%S'; }
log()  { printf '%s UTC %s\n' "$(utc_now)" "$*"; }
note() { printf '%s UTC NOTE: %s\n' "$(utc_now)" "$*" >&2; }
die()  { printf '%s UTC ERROR: %s\n' "$(utc_now)" "$*" >&2; exit 1; }

# Result lines of immediate.sh: PASS|WARN|FAIL|INFO  step <n>: <text>
STEP=0
N_PASS=0
N_WARN=0
N_FAIL=0
N_INFO=0
pass() { N_PASS=$((N_PASS + 1)); printf 'PASS  step %s: %s\n' "$STEP" "$*"; }
warn() { N_WARN=$((N_WARN + 1)); printf 'WARN  step %s: %s\n' "$STEP" "$*"; }
fail() { N_FAIL=$((N_FAIL + 1)); printf 'FAIL  step %s: %s\n' "$STEP" "$*"; }
info() { N_INFO=$((N_INFO + 1)); printf 'INFO  step %s: %s\n' "$STEP" "$*"; }
# The command that corrects the item of the line before.
fix_hint() { printf '      Fix: %s\n' "$*"; }

# ---------------------------------------------------------------- small tools
have() { command -v "$1" >/dev/null 2>&1; }

need_root() {
  [[ "$(id -u)" -eq 0 ]] || die "You are not root. Log in as root or use 'sudo -i'. Then run the script again."
}

# confirm <question>: ask for y or N. The default answer is N. No input (end of file) is N.
confirm() {
  local answer=""
  printf '%s [y/N] ' "$1"
  if ! read -r answer; then answer=""; echo
  elif [[ ! -t 0 ]]; then echo   # The input is not a terminal: end the prompt line.
  fi
  [[ "$answer" == y || "$answer" == Y || "$answer" == yes ]]
}

# systemd_up: true if systemd is the init system and systemctl is available.
systemd_up() { [[ -d /run/systemd/system ]] && have systemctl; }

# ---------------------------------------------------------------- OS
detect_os() {
  local like=""
  [[ -r /etc/os-release ]] || die "The script cannot read /etc/os-release."
  # A subshell reads the file, so the variables of the file do not stay in the script.
  # shellcheck disable=SC1091
  OS_ID="$(. /etc/os-release; echo "${ID:-}")"
  # shellcheck disable=SC1091
  OS_VERSION_ID="$(. /etc/os-release; echo "${VERSION_ID:-}")"
  # shellcheck disable=SC1091
  OS_NAME="$(. /etc/os-release; echo "${PRETTY_NAME:-${ID:-unknown}}")"
  # shellcheck disable=SC1091
  like="$(. /etc/os-release; echo "${ID_LIKE:-}")"
  # shellcheck disable=SC1091
  OS_VARIANT_ID="$(. /etc/os-release; echo "${VARIANT_ID:-}")"
  OS_MAJOR="${OS_VERSION_ID%%.*}"
  case "$OS_ID" in
    almalinux|rocky|rhel|centos|ol|fedora) OS_FAMILY=rhel ;;
    ubuntu) OS_FAMILY=ubuntu ;;
    *)
      if [[ " ${like} " == *" rhel "* ]]; then OS_FAMILY=rhel
      else die "This OS is not supported: ${OS_NAME}. Supported: AlmaLinux, Rocky Linux, RHEL (9 and 10), Fedora Linux (44 and higher) and Ubuntu (24.04 and 26.04)."
      fi ;;
  esac
  # SSH_UNIT is for the scripts that source this file.
  # shellcheck disable=SC2034
  if is_fedora; then
    ADMIN_GROUP=wheel
    SSH_UNIT=sshd
    [[ "$OS_MAJOR" =~ ^[0-9]+$ ]] && ((OS_MAJOR >= FEDORA_MIN)) \
      || die "This Fedora version is not supported: ${OS_NAME}. Supported: Fedora Linux ${FEDORA_MIN} and higher."
    [[ " ${FEDORA_TESTED} " == *" ${OS_MAJOR} "* ]] \
      || note "The guide was tested on Fedora Linux ${FEDORA_TESTED// / and }. This OS is ${OS_NAME}."
  elif [[ "$OS_FAMILY" == rhel ]]; then
    ADMIN_GROUP=wheel
    SSH_UNIT=sshd
    [[ "$OS_MAJOR" == 9 || "$OS_MAJOR" == 10 ]] \
      || note "The guide was tested on the versions 9 and 10. This OS is ${OS_NAME}."
  else
    ADMIN_GROUP=sudo
    SSH_UNIT=ssh
    [[ "$OS_VERSION_ID" == 24.04 || "$OS_VERSION_ID" == 26.04 ]] \
      || note "The guide was tested on Ubuntu 24.04 and 26.04. This OS is ${OS_NAME}."
  fi
}

# is_fedora: true on Fedora Linux. Fedora is in the family rhel. Use this test only for the
# items that are different on Fedora (dnf5, no EPEL, the zones of firewalld, no CIS profile).
is_fedora() { [[ "$OS_ID" == fedora ]]; }

# pkg_installed <package>
pkg_installed() {
  if [[ "$OS_FAMILY" == rhel ]]; then
    rpm -q "$1" >/dev/null 2>&1
  else
    [[ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null || true)" == installed ]]
  fi
}

# pkg_install <package> ...: install packages with the package manager of the OS.
# On Ubuntu, apt does not install the recommended packages. Give each necessary package by name.
pkg_install() {
  if [[ "$OS_FAMILY" == rhel ]]; then
    dnf install -y "$@"
  else
    # A new server or a container can have no package lists.
    if ! compgen -G '/var/lib/apt/lists/*_Packages*' >/dev/null; then apt-get update; fi
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@"
  fi
}

# ---------------------------------------------------------------- users and SSH
user_exists() { getent passwd "$1" >/dev/null 2>&1; }
user_home()   { getent passwd "$1" | cut -d: -f6; }
user_in_admin_group() { id -nG "$1" 2>/dev/null | tr ' ' '\n' | grep -qxF "$ADMIN_GROUP"; }

# user_password_state <user>: prints set, empty, locked or unknown.
user_password_state() {
  local entry field
  if ! entry="$(getent shadow "$1" 2>/dev/null)"; then echo unknown; return 0; fi
  field="$(printf '%s\n' "$entry" | cut -d: -f2)"
  if [[ -z "$field" ]]; then echo empty
  elif [[ "$field" == '!'* || "$field" == '*'* ]]; then echo locked
  else echo set
  fi
}

# user_has_key <user>: true if ~/.ssh/authorized_keys of the user has one key line or more.
user_has_key() {
  local home
  home="$(user_home "$1")"
  [[ -n "$home" && -f "${home}/.ssh/authorized_keys" ]] || return 1
  grep -qE '^[[:space:]]*[^#[:space:]]' "${home}/.ssh/authorized_keys"
}

# user_key_problem <user>: examine if sshd can use ~/.ssh/authorized_keys of the user.
# sshd (StrictModes) refuses the keys if the home directory, ~/.ssh or authorized_keys has a
# different owner or other users can write to it. sshd also reads only the files of
# AuthorizedKeysFile ('sshd -T -C', if that command operates).
# Prints the problem and returns 1 if there is a problem. Prints nothing and returns 0 if not.
user_key_problem() {
  local user="$1" home dir keys owner mode f found=0 match="" dump=""
  home="$(user_home "$user")"
  dir="${home}/.ssh"
  keys="${dir}/authorized_keys"
  if [[ -z "$home" || ! -d "$home" ]]; then echo "The home directory of ${user} does not exist."; return 1; fi
  if ! user_has_key "$user"; then echo "The user ${user} has no SSH key in ${keys}."; return 1; fi
  read -r owner mode < <(stat -L -c '%U %a' "$home" 2>/dev/null || echo "unknown 0")
  if [[ "$owner" != "$user" && "$owner" != root ]] || (( 8#$mode & 8#022 )); then
    echo "The home directory ${home} has the owner ${owner} and the mode ${mode}. sshd refuses the key if a different user owns it or if the group or other users can write to it (StrictModes)."; return 1
  fi
  read -r owner mode < <(stat -c '%U %a' "$dir" 2>/dev/null || echo "unknown 0")
  if [[ "$owner" != "$user" ]] || (( 8#$mode & 8#022 )); then
    echo "${dir} has the owner ${owner} and the mode ${mode}. The owner must be ${user}, and the group and other users must not write to it."; return 1
  fi
  read -r owner mode < <(stat -c '%U %a' "$keys" 2>/dev/null || echo "unknown 0")
  if [[ "$owner" != "$user" ]] || (( 8#$mode & 8#022 )); then
    echo "${keys} has the owner ${owner} and the mode ${mode}. The owner must be ${user}, and the group and other users must not write to it."; return 1
  fi
  # AuthorizedKeysFile: paths relative to the home directory, with the tokens %h, %u and %%.
  if have sshd && dump="$(sshd -T -C "user=${user},host=localhost,addr=127.0.0.1" 2>/dev/null)"; then
    for f in $(awk 'tolower($1) == "authorizedkeysfile" {for (i = 2; i <= NF; i++) print $i}' <<<"$dump"); do
      found=1
      f="${f//%h/$home}"; f="${f//%u/$user}"; f="${f//%%/%}"
      [[ "$f" == /* ]] || f="${home}/${f}"
      [[ "$f" == "$keys" ]] && match=yes
    done
    if ((found)) && [[ -z "$match" ]]; then
      echo "AuthorizedKeysFile of sshd does not contain ${keys}. sshd does not read the key of ${user} in this file."; return 1
    fi
  fi
  return 0
}

# sshd_config_dump: the effective configuration of the SSH server (sshd -T), in lower case keys.
# OpenSSH 10.5 (Fedora 45) writes the keys of sshd -T in mixed case, for example PermitRootLogin.
# Returns 1 if sshd is not installed or if sshd -T stops with an error.
sshd_config_dump() {
  have sshd || return 1
  sshd -T 2>/dev/null | awk '{$1 = tolower($1); print}'
}

# sshd_ports: the ports of the SSH server, one on each line. Default: 22.
sshd_ports() {
  local ports="" dump=""
  if have sshd && ! dump="$(sshd -T 2>&1)"; then
    note "'sshd -T' stopped with an error, thus the script uses the port 22. The error: $(printf '%s' "$dump" | head -n 3 | paste -sd ' ' -)"
    dump=""
  fi
  ports="$(printf '%s\n' "$dump" | awk 'tolower($1) == "port" {print $2}' || true)"
  [[ -n "$ports" ]] || ports=22
  printf '%s\n' "$ports"
}

# sshd_allowed_users: the users in AllowUsers, one on each line (a part "@host" is removed).
sshd_allowed_users() {
  sshd_config_dump | awk '$1 == "allowusers" {for (i = 2; i <= NF; i++) print $i}' | sed 's/@.*//' || true
}

# ssh_access_problem: examine if a hardened SSH server will let an administrator in.
# The CIS fix script and step 4 of immediate.sh disable the root login and the password login.
# Prints the problem and returns 1 if no user is in AllowUsers with an authorized key that sshd
# can use (user_key_problem) and membership of the admin group. Prints the name of the user
# and returns 0 if one is.
ssh_access_problem() {
  local users u
  if ! have sshd; then echo "sshd is not installed. The script cannot examine the SSH access."; return 1; fi
  if ! sshd_config_dump >/dev/null; then
    echo "'sshd -T' stopped with an error. Run 'sshd -T' and correct the configuration."; return 1
  fi
  users="$(sshd_allowed_users)"
  if [[ -z "$users" ]]; then echo "AllowUsers is not set in the SSH configuration."; return 1; fi
  for u in $users; do
    if user_exists "$u" && user_key_problem "$u" >/dev/null && user_in_admin_group "$u"; then echo "$u"; return 0; fi
  done
  echo "No user in AllowUsers ($(echo "$users" | paste -sd ' ' -)) has an authorized key that sshd can use and is in the group ${ADMIN_GROUP}."
  return 1
}

# ---------------------------------------------------------------- firewall
# firewall_port_allowed <port>: true if the permanent rules of the firewall accept the TCP port.
# RHEL family: firewalld, default zone. Ubuntu: ufw. The firewall does not have to be active.
firewall_port_allowed() {
  local port="$1" zone="" services="" ports="" rules=""
  if [[ "$OS_FAMILY" == rhel ]]; then
    have firewall-cmd || return 1
    if firewall-cmd --state >/dev/null 2>&1; then
      zone="$(firewall-cmd --get-default-zone 2>/dev/null || true)"
      services="$(firewall-cmd --permanent --zone="$zone" --list-services 2>/dev/null || true)"
      ports="$(firewall-cmd --permanent --zone="$zone" --list-ports 2>/dev/null || true)"
    else
      have firewall-offline-cmd || return 1
      zone="$(firewall-offline-cmd --get-default-zone 2>/dev/null || true)"
      services="$(firewall-offline-cmd --zone="$zone" --list-services 2>/dev/null || true)"
      ports="$(firewall-offline-cmd --zone="$zone" --list-ports 2>/dev/null || true)"
    fi
    if [[ "$port" == 22 && " ${services} " == *" ssh "* ]]; then return 0; fi
    [[ " ${ports} " == *" ${port}/tcp "* ]]
  else
    have ufw || return 1
    rules="$(ufw show added 2>/dev/null || true)"
    if grep -Eq "^ufw (allow|limit)( .*)? (port )?${port}(/tcp)?( .*)?\$" <<<"$rules"; then return 0; fi
    [[ "$port" == 22 ]] && grep -Eq '^ufw (allow|limit)( .*)? (OpenSSH|ssh)( .*)?$' <<<"$rules"
  fi
}

# ---------------------------------------------------------------- CIS content
# cis_content: set CIS_AVAILABLE, BASE_PROFILE and the expected DS_FILE for this OS.
cis_content() {
  local name
  CIS_AVAILABLE=no
  # The SCAP Security Guide has only a DRAFT CIS profile for Fedora. This guide does not use it.
  if is_fedora; then
    return 0
  elif [[ "$OS_FAMILY" == rhel ]]; then
    case "$OS_ID" in
      almalinux) name=almalinux ;;
      rocky) name=rl ;;
      centos) name=cs ;;
      *) name="$OS_ID" ;;   # rhel, ol
    esac
    DS_FILE="${SSG_CONTENT_DIR}/ssg-${name}${OS_MAJOR}-ds.xml"
    BASE_PROFILE="${SSG_ID_PREFIX}_profile_cis_server_l1"
    CIS_AVAILABLE=yes
  elif [[ " ${SSG_UBUNTU_VERSIONS} " == *" ${OS_VERSION_ID} "* ]]; then
    DS_FILE="${HARDEN_DIR}/ssg-ubuntu${OS_VERSION_ID//./}-ds.xml"
    BASE_PROFILE="${SSG_ID_PREFIX}_profile_cis_level1_server"
    CIS_AVAILABLE=yes
  fi
}

# require_cis_content: stop if no CIS profile is available for this OS.
require_cis_content() {
  cis_content
  [[ "$CIS_AVAILABLE" == yes ]] && return 0
  if is_fedora; then
    die "No CIS profile: this guide has no CIS Level 1 Server profile for ${OS_NAME}." \
        "The SCAP Security Guide has only a DRAFT CIS profile for Fedora. The guide does not use it." \
        "The scan and the remediation are not available on this OS. immediate.sh operates on this OS."
  fi
  die "No CIS profile: SCAP Security Guide ${SSG_VERSION} has no CIS Level 1 Server profile for ${OS_NAME}." \
      "The scan and the remediation are not available on this OS. immediate.sh operates on this OS."
}

harden_dir() {
  mkdir -p "$HARDEN_DIR"
  chmod 0700 "$HARDEN_DIR"
}

sha512_ok() { echo "${SSG_ZIP_SHA512}  $1" | sha512sum -c --status - 2>/dev/null; }

# fetch_ubuntu_datastream: put the datastream of the upstream release in HARDEN_DIR.
# If HARDEN_DIR already has the zip file with the correct SHA-512, the script does not
# download it again. Thus you can copy the zip file to a server without internet access.
fetch_ubuntu_datastream() {
  local zip="${HARDEN_DIR}/${SSG_ZIP_NAME}" marker="${DS_FILE}.version" member
  local progress=(-sS)
  member="scap-security-guide-${SSG_VERSION}/$(basename "$DS_FILE")"
  if [[ -s "$DS_FILE" && "$(cat "$marker" 2>/dev/null || true)" == "$SSG_VERSION" ]]; then
    log "The datastream ${DS_FILE} (SCAP Security Guide ${SSG_VERSION}) is available."
    return 0
  fi
  if [[ -f "$zip" ]] && sha512_ok "$zip"; then
    log "Use the file ${zip}. Its SHA-512 is correct."
  else
    [[ -t 2 ]] && progress=(--progress-bar)
    log "Download ${SSG_ZIP_URL} (183 MB)"
    curl -fL --retry 3 "${progress[@]}" -o "${zip}.part" "$SSG_ZIP_URL" \
      || { rm -f "${zip}.part"; die "The download failed. Make sure that the server can connect to github.com."; }
    mv -f "${zip}.part" "$zip"
    if ! sha512_ok "$zip"; then
      rm -f "$zip"
      die "The SHA-512 of the download is not equal to the value in common.sh. The script removed the file."
    fi
    log "The SHA-512 of the download is correct."
  fi
  unzip -j -o -q "$zip" "$member" -d "$HARDEN_DIR" \
    || die "The script cannot extract ${member} from ${zip}."
  chmod 0600 "$DS_FILE"
  echo "$SSG_VERSION" > "$marker"
  rm -f "$zip"
  log "Wrote ${DS_FILE}. Removed the zip file."
}

# install_scanner: install the OpenSCAP packages if they are missing and find the datastream.
install_scanner() {
  local missing=() found=()
  harden_dir
  if [[ "$OS_FAMILY" == rhel ]]; then
    have oscap || missing+=(openscap-scanner)
    have autotailor || missing+=(openscap-utils)
    compgen -G "${SSG_CONTENT_DIR}/ssg-*-ds.xml" >/dev/null || missing+=(scap-security-guide)
  else
    have oscap || missing+=(openscap-scanner)
    have autotailor || missing+=(openscap-utils)
    have curl || missing+=(curl ca-certificates)
    have unzip || missing+=(unzip)
  fi
  if ((${#missing[@]} > 0)); then
    log "Install the packages: ${missing[*]}"
    pkg_install "${missing[@]}" || die "The package manager cannot install: ${missing[*]}"
  fi
  have oscap || die "oscap is not installed."
  have autotailor || die "autotailor is not installed."
  if [[ "$OS_FAMILY" == ubuntu ]]; then
    fetch_ubuntu_datastream
  elif [[ ! -f "$DS_FILE" ]]; then
    # The name of the datastream is different on some distributions. Look for one file of this OS version.
    mapfile -t found < <(compgen -G "${SSG_CONTENT_DIR}/ssg-*${OS_MAJOR}-ds.xml" || true)
    if ((${#found[@]} == 1)); then
      note "The datastream ${DS_FILE} does not exist. The script uses ${found[0]}."
      DS_FILE="${found[0]}"
    else
      die "The script cannot find the datastream ${DS_FILE}. Files in ${SSG_CONTENT_DIR}:" \
          "$(cd "$SSG_CONTENT_DIR" 2>/dev/null && ls ssg-*-ds.xml 2>/dev/null | tr '\n' ' ')"
    fi
  fi
  [[ -s "$DS_FILE" ]] || die "The datastream ${DS_FILE} is missing or empty."
  grep -qF "id=\"${BASE_PROFILE}\"" "$DS_FILE" \
    || die "The datastream ${DS_FILE} has no profile ${BASE_PROFILE}."
}

# tailoring_lines <file>: the lines of a tailoring source file without comments and spaces.
tailoring_lines() {
  [[ -f "$1" ]] || die "The file $1 is missing."
  sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | grep -v '^$' || true
}

# build_tailoring: make TAILORING_FILE with autotailor from tailoring/<family>.unselect and
# tailoring/<family>.values. A rule or a variable that is not in the datastream of this OS
# version is skipped (one line "SKIP ..." for each). Sets TAILORED_PROFILE.
# The ID of the tailored profile is always the ID of the base profile and "_customized".
# The option --new-profile-id sets it, because the default of autotailor is different
# in the versions of OpenSCAP: OpenSCAP 1.3.9 (Ubuntu 24.04) keeps the ID of the base profile.
build_tailoring() {
  local unselect_file="${TAILORING_SRC_DIR}/${OS_FAMILY}.unselect"
  local values_file="${TAILORING_SRC_DIR}/${OS_FAMILY}.values"
  local args=(--new-profile-id "${BASE_PROFILE}_customized"
              --title "CIS Level 1 Server with the tailoring of the server hardening guide")
  local line id n_unselect=0 n_values=0
  TAILORING_SKIPPED=0
  while IFS= read -r id; do
    [[ "$id" =~ ^[A-Za-z0-9_.-]+$ ]] || die "${unselect_file}: '${id}' is not a rule ID."
    if grep -qF "id=\"${SSG_ID_PREFIX}_rule_${id}\"" "$DS_FILE"; then
      args+=(--unselect "$id"); n_unselect=$((n_unselect + 1))
    else
      log "SKIP rule ${id}: it is not in the datastream of this OS version."
      TAILORING_SKIPPED=$((TAILORING_SKIPPED + 1))
    fi
  done < <(tailoring_lines "$unselect_file")
  while IFS= read -r line; do
    [[ "$line" =~ ^[A-Za-z0-9_.-]+=.+$ ]] || die "${values_file}: '${line}' is not a line 'name=value'."
    id="${line%%=*}"
    if grep -qF "id=\"${SSG_ID_PREFIX}_value_${id}\"" "$DS_FILE"; then
      args+=(--var-value "$line"); n_values=$((n_values + 1))
    else
      log "SKIP variable ${id}: it is not in the datastream of this OS version."
      TAILORING_SKIPPED=$((TAILORING_SKIPPED + 1))
    fi
  done < <(tailoring_lines "$values_file")
  rm -f "$TAILORING_FILE"
  log "Run: autotailor $(printf '%q ' "${args[@]}")--output ${TAILORING_FILE} ${DS_FILE} ${BASE_PROFILE}"
  autotailor "${args[@]}" --output "$TAILORING_FILE" "$DS_FILE" "$BASE_PROFILE" \
    || die "autotailor stopped with an error."
  [[ -s "$TAILORING_FILE" ]] || die "autotailor did not write ${TAILORING_FILE}."
  chmod 0600 "$TAILORING_FILE"
  TAILORED_PROFILE="$(sed -n 's/.*Profile id="\([^"]*\)".*/\1/p' "$TAILORING_FILE" | head -n 1)"
  [[ -n "$TAILORED_PROFILE" ]] || die "The script cannot find the profile ID in ${TAILORING_FILE}."
  log "Wrote ${TAILORING_FILE}. Rules not selected: ${n_unselect}. Values set: ${n_values}. Skipped: ${TAILORING_SKIPPED}."
  log "Tailored profile ID: ${TAILORED_PROFILE}"
}
