#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# remediate.sh - make the fix script of the tailored CIS Level 1 Server profile, and apply it.
#
# Usage: sudo ./server/remediate.sh [--apply] [-h|--help]
#
# Run the script as root on the VPS. It does these steps:
#   1. It installs the scanner and makes HARDEN_DIR/tailoring.xml, the same as scan.sh.
#   2. It writes the fix script HARDEN_DIR/fix_<yyyy-MM-dd_HH-mm-ss>.sh with the mode 0700:
#      only root can read, change and run it. The script has one fix for each rule of the
#      tailored profile. It shows the number of fixes and of the rules without a fix.
# Without --apply, the script stops here. It does not change the configuration of the server.
# Read the fix script before you use --apply.
#
# With --apply, the script also does these steps:
#   3. It stops if no user in AllowUsers has an SSH key and is in the admin group
#      (wheel or sudo), or if the firewall does not allow each SSH port.
#   4. It shows a summary. Type the word APPLY to continue. All other input stops the script.
#   5. It runs the fix script. The output goes to HARDEN_DIR/fix_<yyyy-MM-dd_HH-mm-ss>.log.
#   6. It tests the SSH configuration with 'sshd -t'. If the test passes, it reloads the
#      SSH server, so that a new login uses the new configuration. Open sessions stay open.
#   7. It tells you to test a new login, to reboot, and to scan again with scan.sh.
#
# Operating systems: the same as scan.sh. On Ubuntu 26.04 and on Fedora Linux, the script
# stops with exit code 1: no CIS profile.
#
# CAUTION: The fix script has no undo. Make a snapshot of the server at the provider first.
#
# Options:
#   --apply      Also apply the fix script (steps 3 to 7).
#   -h, --help   Show this help.
#
# Values that you can set in the environment:
#   HARDEN_DIR   Directory for the files. Default: /root/hardening (mode 0700).
#
# Exit codes:
#   0  The fix script is written. With --apply: the fix script ran and 'sshd -t' passed.
#   1  An error occurred, or the script did not apply the fix script (a check failed,
#      or the input was not APPLY), or 'sshd -t' failed after the fix script.
#   2  The usage is not correct.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

usage() { sed -n '4,/^set -euo pipefail$/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0"; }

apply=no
while (($# > 0)); do
  case "$1" in
    --apply) apply=yes ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

need_root
detect_os
require_cis_content
log "OS: ${OS_NAME} (family ${OS_FAMILY})"

# Step 1: the scanner, the content and the tailoring file.
install_scanner
log "Datastream: ${DS_FILE}"
build_tailoring

# Step 2: the fix script.
stamp="$(utc_stamp)"
fix="${HARDEN_DIR}/fix_${stamp}.sh"
fixlog="${HARDEN_DIR}/fix_${stamp}.log"
umask 077
log "Write the fix script for the profile ${TAILORED_PROFILE}."
oscap xccdf generate fix --profile "$TAILORED_PROFILE" --tailoring-file "$TAILORING_FILE" \
  --fix-type bash --output "$fix" "$DS_FILE" \
  || die "oscap could not write the fix script."
[[ -s "$fix" ]] || die "oscap did not write the fix script ${fix}."
chmod 0700 "$fix"

n_fix="$(grep -c '^# BEGIN fix' "$fix" || true)"
n_missing="$(grep -c 'IS MISSING' "$fix" || true)"
log "Wrote ${fix}"
log "Rules in the fix script: ${n_fix}. Rules without an automatic fix: ${n_missing}."
log "To show the rules without a fix: grep 'IS MISSING' ${fix}"

# On Ubuntu, a fix script without the value ufw removes ufw. Do not continue with such a script.
if [[ "$OS_FAMILY" == ubuntu ]] && ! grep -qF "var_network_filtering_service='ufw'" "$fix"; then
  die "The fix script does not set var_network_filtering_service to ufw. It can remove ufw." \
      "Add the line 'var_network_filtering_service=ufw' to tailoring/ubuntu.values and run the script again."
fi

if [[ "$apply" == no ]]; then
  log "The script did not change the configuration of the server."
  log "Next: read the fix script. Then run: $0 --apply"
  exit 0
fi

# Step 3: the checks before the remediation.
if ! admin="$(ssh_access_problem)"; then
  die "The script does not apply the fix script. ${admin}" \
      "The fix script disables the SSH login of root. Do steps 3 and 4 of chapter 01 first."
fi
mapfile -t ports < <(sshd_ports)
for port in "${ports[@]}"; do
  firewall_port_allowed "$port" \
    || die "The script does not apply the fix script. The firewall does not allow the SSH port ${port}/tcp," \
           "and the fix script starts the firewall. Do step 6 of chapter 01 first."
done

# Step 4: the summary and the confirmation.
cat <<EOF

Summary of the remediation
  OS:               ${OS_NAME}
  Tailored profile: ${TAILORED_PROFILE}
  Fix script:       ${fix}
  Rules:            ${n_fix} (without an automatic fix: ${n_missing})
  Log:              ${fixlog}
  Admin user:       ${admin} (in AllowUsers, has an SSH key, is in the group ${ADMIN_GROUP})
  SSH ports:        ${ports[*]} (the firewall allows them)

WARNING: The fix script has no undo. Make a snapshot of the server at the provider first.
WARNING: Make sure that the console of the provider operates and that you know the root password.
WARNING: Keep a second SSH session open until a new login operates.
WARNING: The fix script disables the SSH login of root and changes PAM, sudo, the firewall,
         the kernel parameters and the mounts.

EOF
printf 'Type APPLY to run the fix script: '
answer=""
if ! read -r answer; then echo; fi
[[ "$answer" == APPLY ]] || die "The input was not APPLY. The script did not change the server."

# Step 5: the fix script.
log "Run ${fix}. The output goes to ${fixlog}. This can continue for some minutes."
rc=0
{
  printf '%s UTC start of %s\n' "$(utc_now)" "$fix"
  bash "$fix" || rc=$?
  printf '%s UTC end of %s, exit code %s\n' "$(utc_now)" "$fix" "$rc"
} >"$fixlog" 2>&1 || true
chmod 0600 "$fixlog"
log "The fix script stopped with the exit code ${rc}. This code shows only the result of the last fix."
log "Read the log for errors: grep -n -i -E 'error|fail|cannot' ${fixlog}"

# Step 6: the SSH configuration.
if ! sshd -t; then
  die "'sshd -t' found an error in the SSH configuration. Do not close your SSH session." \
      "Correct the error. Then run 'sshd -t' again. Do not reboot before the test passes."
fi
log "'sshd -t' passed."
if systemd_up; then
  if systemctl reload "$SSH_UNIT"; then
    log "Reloaded the SSH server (${SSH_UNIT}). A new login uses the new configuration."
  else
    note "The script could not reload ${SSH_UNIT}. The new SSH configuration applies after the reboot."
  fi
fi
if have findmnt && ! findmnt --verify >/dev/null 2>&1; then
  note "'findmnt --verify' found an error in /etc/fstab. Correct it before you reboot."
fi

# Step 7: the next steps.
ssh_cmd="ssh"
[[ "${ports[0]}" == 22 ]] || ssh_cmd="ssh -p ${ports[0]}"
cat <<EOF

Next steps:
  1. On your computer, in a new terminal, log in: ${ssh_cmd} ${admin}@<server>
     Then run 'sudo -v'. Keep this session open until the login operates.
  2. Reboot the server: systemctl reboot
  3. Log in again, and scan again: sudo ./server/scan.sh
EOF
exit 0
