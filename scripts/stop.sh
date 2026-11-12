#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# stop.sh - this repo has no service and no pod. The script stops nothing.
#
# The test containers of tests/test-content.sh stop when the test ends.
# To remove them and the images, use ./scripts/uninstall.sh.
# Exit code: 0, or 2 = incorrect usage.
#
# Usage: ./scripts/stop.sh [-h|--help]

set -euo pipefail
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

log "This repo has no service and no pod. Nothing to stop."
