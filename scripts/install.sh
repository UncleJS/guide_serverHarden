#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# install.sh - prepare a development computer for the tests of this repo.
#
# Steps:
#   1. Examine the prerequisites: podman is installed and rootless, the user is not root,
#      and a systemd user session operates (systemctl --user).
#   2. Build the test images (scripts/build.sh).
# This repo has no Quadlet units, no service and no pod. The script installs no unit
# into ~/.config/containers/systemd/ and does not run daemon-reload.
# This script does not change a VPS. The scripts for a VPS are in server/.
# Exit code: 0 = complete, 1 = a prerequisite is missing or a build failed, 2 = incorrect usage.
#
# Usage: ./scripts/install.sh [--no-build] [-h|--help]
#   --no-build   Examine the prerequisites only. Do not build the images.

set -euo pipefail
BUILD=yes
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    --no-build) BUILD=no ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

log "Examine the prerequisites"
require_podman
log "PASS: podman $(podman version --format '{{.Client.Version}}' 2>/dev/null || echo '?') is installed and rootless."
command -v systemctl >/dev/null 2>&1 || die "systemctl is not installed. A systemd user session is necessary."
state="$(systemctl --user is-system-running 2>/dev/null || true)"
case "$state" in
  running|degraded) log "PASS: the systemd user session operates (state: ${state})." ;;
  *) die "The systemd user session does not operate (state: ${state:-none}). Log in again as this user, or run 'loginctl enable-linger \$USER' as root. Then run the script again." ;;
esac

if [[ "$BUILD" == yes ]]; then
  "${REPO_ROOT}/scripts/build.sh"
else
  log "Skip the image build (--no-build)."
fi
log "This repo has no Quadlet units. No unit is installed into ${UNIT_DIR}."
log "Install complete. Run the tests: ./tests/test-content.sh. Run the checks: ./scripts/lint.sh."
