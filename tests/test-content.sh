#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# test-content.sh - test the server scripts and the SCAP content on each supported OS (dev only).
#
# Run this script on a development computer with rootless Podman. Do not run it on a VPS.
# For each OS, the script builds one test image from tests/Containerfile (the OS, the
# packages of a small VPS and a copy of this repo; no bind mount). Then it runs
# tests/in-container.sh in a container of that image. The server scripts run only in the container:
#   immediate  server/immediate.sh in report mode: exit code 0 or 1, step lines, no change in /etc.
#   tailor     server/scan.sh --tailor-only: autotailor must accept the tailoring, no error.
#   scan       server/scan.sh: exit code 0 or 3, the HTML report and the ARF results are written.
#   remediate  server/remediate.sh without --apply: a fix script is written, no change in /etc.
# ubuntu2604, fedora44 and fedora45 have no CIS profile: immediate as above, and scan.sh and
# remediate.sh must stop with exit code 1 and the message "No CIS profile".
# tailor-ids: an ID in tailoring/ubuntu.* that ubuntu2404 skips is a FAIL. An ID in
# tailoring/rhel.* that alma9 and alma10 both skip is a FAIL (only if both are tested).
# rocky10 and rhel10 show the IDs of tailoring/rhel.* that their datastream does not have.
# The containers have network access: scan.sh installs the OpenSCAP packages, and on
# Ubuntu 24.04 it downloads the SCAP Security Guide zip file (183 MB) from github.com.
# The download occurs one time for each test run of ubuntu2404.
# The test images and containers have the label io.unclejs.repo=guide_serverharden.
# The script removes them at the end. The pulled OS images stay (scripts/uninstall.sh removes them).
# Exit code: 0 = all tests passed, 1 = one test or more failed, 2 = incorrect usage.
#
# Usage: ./tests/test-content.sh [--keep] [<os> ...] [-h|--help]
#   --keep   Do not remove the test containers and the test images at the end.
#   <os>     Test only these OS: rocky10 rhel10 alma9 alma10 ubuntu2404 ubuntu2604 fedora44
#            fedora45. Default: all eight. rocky10 and rhel10 are the main targets.

set -euo pipefail
KEEP=no
WANTED=()
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    --keep) KEEP=yes ;;
    -*) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
    *) WANTED+=("$arg") ;;
  esac
done
# shellcheck source=../scripts/common.sh
source "$(dirname "$0")/../scripts/common.sh"

if ((${#WANTED[@]} > 0)); then
  if ! bad="$(valid_os_names "${WANTED[@]}")"; then
    echo "Unknown OS name: ${bad}. Names: ${OS_NAMES[*]} (use --help)" >&2
    exit 2
  fi
else
  WANTED=("${OS_NAMES[@]}")
fi
require_podman

cleanup() {
  local os
  if [[ "$KEEP" == yes ]]; then
    log "KEPT (--keep): the containers ${CONTAINER_PREFIX}test_<os> and the images ${IMAGE_PREFIX}test_<os>:latest."
    return 0
  fi
  for os in "${WANTED[@]}"; do
    podman rm -f --ignore "$(test_container "$os")" >/dev/null 2>&1 || true
    podman rmi -f --ignore "$(test_image "$os")" >/dev/null 2>&1 || true
  done
  prune_dangling
  log "Removed the test containers and the test images."
}
trap cleanup EXIT

ROWS=()      # os|step|PASS or FAIL|text
FAILED=0
declare -A SKIPS=()   # "<os> <kind> <id>" -> 1

record() {   # record <os> <step> <PASS|FAIL> <text>
  ROWS+=("$1|$2|$3|$4")
  [[ "$3" == PASS ]] || FAILED=$((FAILED + 1))
  log "$(printf '%-4s %-10s %-10s %s' "$3" "$1" "$2" "$4")"
}

for os in "${WANTED[@]}"; do
  image="$(test_image "$os")"
  name="$(test_container "$os")"
  log "Build ${image} from $(os_base_image "$os")"
  # The build output is long. The script shows the end of it only if the build fails.
  if ! out="$(build_test_image "$os" 2>&1)"; then
    printf '%s\n' "$out" | tail -n 30 | sed 's/^/    /'
    record "$os" build FAIL "The build of ${image} failed."
    continue
  fi
  record "$os" build PASS "$image"

  args=()
  os_has_cis "$os" || args+=(--no-cis)
  if os_has_cis "$os"; then steps=(immediate tailor scan remediate); else steps=(immediate scan remediate); fi
  podman rm -f --ignore "$name" >/dev/null 2>&1 || true
  log "Run tests/in-container.sh ${args[*]} in the container ${name}"
  declare -A got=()
  ended=no
  while IFS= read -r line; do
    printf '    %s\n' "$line"
    case "$line" in
      "TEST "*)
        read -r _ step res text <<<"$line"
        got[$step]=1
        record "$os" "$step" "$res" "$text"
        ;;
      "SKIPID "*)
        read -r _ kind id <<<"$line"
        SKIPS["${os} ${kind} ${id}"]=1
        ;;
      TEST_END) ended=yes ;;
    esac
  done < <(podman run --name "$name" --label "$REPO_LABEL" --pull=never "$image" \
             /guide/tests/in-container.sh "${args[@]}" 2>&1 || true)
  for step in "${steps[@]}"; do
    [[ -n "${got[$step]:-}" ]] || record "$os" "$step" FAIL "No result: the test in the container stopped before this step."
  done
  [[ "$ended" == yes ]] || record "$os" end FAIL "The test in the container stopped before its last line."
  unset got
done

# ---------------------------------------------------------------- tailor-ids
# skipped_on <os>: the "<kind> <id>" values that scan.sh skipped on the OS.
skipped_on() {
  local k
  for k in "${!SKIPS[@]}"; do [[ "$k" == "$1 "* ]] && echo "${k#"$1" }"; done | sort -u
}
tested() { printf '%s\n' "${WANTED[@]}" | grep -qxF "$1"; }
if tested ubuntu2404; then
  ids="$(skipped_on ubuntu2404 | tr '\n' ' ')"
  if [[ -n "$ids" ]]; then record ubuntu2404 tailor-ids FAIL "These IDs are not in the Ubuntu 24.04 datastream: ${ids}"
  else record ubuntu2404 tailor-ids PASS "The datastream has each ID of tailoring/ubuntu.*."; fi
fi
if tested alma9 && tested alma10; then
  ids="$(comm -12 <(skipped_on alma9) <(skipped_on alma10) | tr '\n' ' ')"
  if [[ -n "$ids" ]]; then record rhel tailor-ids FAIL "These IDs are not in the AlmaLinux 9 or 10 datastream: ${ids}"
  else record rhel tailor-ids PASS "Each ID of tailoring/rhel.* is in the AlmaLinux 9 or 10 datastream."; fi
else
  for os in alma9 alma10; do
    tested "$os" || continue
    ids="$(skipped_on "$os" | tr '\n' ' ')"
    [[ -z "$ids" ]] || log "INFO: ${os} skipped these IDs (test alma9 and alma10 together to find IDs that are in no datastream): ${ids}"
  done
fi

for os in rocky10 rhel10; do
  tested "$os" || continue
  ids="$(skipped_on "$os" | tr '\n' ' ')"
  [[ -z "$ids" ]] || log "INFO: ${os} skipped these IDs of tailoring/rhel.* (not in its datastream): ${ids}"
done

# ---------------------------------------------------------------- summary
echo
printf '%-11s %-11s %-5s %s\n' OS Step Result Text
for row in "${ROWS[@]}"; do
  IFS='|' read -r c1 c2 c3 c4 <<<"$row"
  printf '%-11s %-11s %-5s %s\n' "$c1" "$c2" "$c3" "$c4"
done
echo
if ((FAILED > 0)); then
  log "FAIL: ${FAILED} test(s) failed."
  exit 1
fi
log "PASS: all tests passed."
