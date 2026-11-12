#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# start.sh - this repo has no service and no pod. The script starts nothing.
#
# The repo is a guide with scripts for a VPS (server/). On a development computer,
# the repo has only checks and tests. They run in containers that stop at the end:
#   ./scripts/lint.sh          shellcheck and markdownlint
#   ./tests/test-content.sh    the server scripts and the SCAP content on each OS
# Exit code: 0, or 2 = incorrect usage.
#
# Usage: ./scripts/start.sh [-h|--help]

set -euo pipefail
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

log "This repo has no service and no pod. Nothing to start. There is no URL and no port."
log "Run the checks: ./scripts/lint.sh. Run the tests: ./tests/test-content.sh."
