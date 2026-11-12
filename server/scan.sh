#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# scan.sh - scan the server with OpenSCAP and the CIS Level 1 Server profile.
#
# Usage: sudo ./server/scan.sh [--tailor-only] [--no-tailoring] [-h|--help]
#
# Run the script as root on the VPS. It does these steps:
#   1. It installs OpenSCAP and the SCAP Security Guide if they are missing.
#      On Ubuntu 24.04 it downloads the upstream release of the SCAP Security Guide
#      and compares its SHA-512 with the value in common.sh.
#   2. It makes HARDEN_DIR/tailoring.xml from tailoring/<family>.unselect and
#      tailoring/<family>.values. It shows the ID of the tailored profile.
#   3. It scans the server and writes two files:
#        HARDEN_DIR/cis-l1_<yyyy-MM-dd_HH-mm-ss>.html     the report for a person
#        HARDEN_DIR/cis-l1_<yyyy-MM-dd_HH-mm-ss>.arf.xml  the full results (ARF)
# The scan does not change the configuration of the server. Step 1 can install packages.
# Operating systems: AlmaLinux, Rocky Linux and RHEL (9 and 10) and Ubuntu 24.04. On
# Ubuntu 26.04 and on Fedora Linux, the script stops with exit code 1: no CIS profile.
#
# Options:
#   --tailor-only    Do steps 1 and 2. Do not scan.
#   --no-tailoring   Do steps 1 and 3. Scan with the profile without the tailoring.
#   -h, --help       Show this help.
#
# Values that you can set in the environment:
#   HARDEN_DIR   Directory for the files. Default: /root/hardening (mode 0700).
#
# Exit codes:
#   0  No rule failed. With --tailor-only: the tailoring file is complete.
#   3  One rule or more failed. Read the report.
#   1  An error occurred, for example no CIS profile for this OS.
#   2  The usage is not correct.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

usage() { sed -n '4,/^set -euo pipefail$/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0"; }

tailor_only=no
tailoring=yes
while (($# > 0)); do
  case "$1" in
    --tailor-only) tailor_only=yes ;;
    --no-tailoring) tailoring=no ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done
if [[ "$tailor_only" == yes && "$tailoring" == no ]]; then
  printf 'Do not use --tailor-only and --no-tailoring together.\n\n' >&2
  usage >&2
  exit 2
fi

need_root
detect_os
require_cis_content
log "OS: ${OS_NAME} (family ${OS_FAMILY})"

# Step 1: the scanner and the content.
install_scanner
log "Datastream: ${DS_FILE}"
log "Profile: ${BASE_PROFILE}"

# Step 2: the tailoring file.
if [[ "$tailoring" == yes ]]; then
  build_tailoring
  if [[ "$tailor_only" == yes ]]; then
    log "The tailoring file is complete. The script did not scan (--tailor-only)."
    exit 0
  fi
fi

# Step 3: the scan.
stamp="$(utc_stamp)"
report="${HARDEN_DIR}/cis-l1_${stamp}.html"
arf="${HARDEN_DIR}/cis-l1_${stamp}.arf.xml"
eval_args=(xccdf eval)
if [[ "$tailoring" == yes ]]; then
  eval_args+=(--profile "$TAILORED_PROFILE" --tailoring-file "$TAILORING_FILE")
  log "Scan with the tailored profile ${TAILORED_PROFILE}. This can continue for some minutes."
else
  eval_args+=(--profile "$BASE_PROFILE")
  log "Scan with the profile ${BASE_PROFILE} without the tailoring. This can continue for some minutes."
fi
eval_args+=(--results-arf "$arf" --report "$report" "$DS_FILE")

# The files of the scan show the weak points of the server. Only root can read them.
umask 077
rc=0
oscap "${eval_args[@]}" || rc=$?

[[ -s "$report" && -s "$arf" ]] || die "oscap stopped with the exit code ${rc} and did not write the report."
chmod 0600 "$report" "$arf"

# Count the results of the rules in the ARF file.
log "Results of the rules:"
grep -oE '<([A-Za-z0-9-]+:)?result>[a-z]+</([A-Za-z0-9-]+:)?result>' "$arf" \
  | sed -E 's/<[^>]*>//g' | sort | uniq -c | sed 's/^/    /' || true
log "Report:  ${report}"
log "Results: ${arf}"

case "$rc" in
  0) log "No rule failed."; exit 0 ;;
  2) log "One rule or more failed. Read the report."; exit 3 ;;
  *) die "oscap stopped with the exit code ${rc}." ;;
esac
