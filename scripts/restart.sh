#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# restart.sh - stop, then start (calls stop.sh and start.sh).
#
# This repo has no service and no pod: the two scripts only tell this.
# Exit code: 0, or 2 = incorrect usage.
#
# Usage: ./scripts/restart.sh [-h|--help]

set -euo pipefail
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
"$(dirname "$0")/stop.sh"
"$(dirname "$0")/start.sh"
