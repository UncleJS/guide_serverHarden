#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# lint.sh - run all checks in containers: shellcheck and markdownlint.
#
# The checks run during a podman build of lint/Containerfile. The build fails if a check fails.
#   - shellcheck, all levels: server/immediate.sh, server/scan.sh, server/remediate.sh,
#     scripts/*.sh, tests/*.sh. Level "warning" without SC2034: server/common.sh.
#   - markdownlint-cli2: all **/*.md files with the rules of .markdownlint-cli2.yaml.
# The image tags come from scripts/common.sh (build arguments).
# The lint image is localhost/guide_serverharden_lint:latest. The script removes it after the run.
# Exit code: 0 = all checks passed, 1 = a check failed, 2 = incorrect usage.
#
# Usage: ./scripts/lint.sh [-h|--help]

set -euo pipefail
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"
require_podman

cleanup() {
  podman rmi -f --ignore "$LINT_IMAGE" >/dev/null 2>&1 || true
  prune_dangling
}
trap cleanup EXIT
log "Build ${LINT_IMAGE} from lint/Containerfile (the checks run during the build)"
if ! podman build --layers=false --pull=missing --target all \
     --label "$REPO_LABEL" \
     --build-arg "IMAGE_SHELLCHECK=${IMAGE_SHELLCHECK}" \
     --build-arg "IMAGE_MARKDOWNLINT=${IMAGE_MARKDOWNLINT}" \
     -t "$LINT_IMAGE" -f "${REPO_ROOT}/lint/Containerfile" "$REPO_ROOT"; then
  die "A check failed. Read the output above, correct the problem, then run the script again."
fi
log "All checks passed."
