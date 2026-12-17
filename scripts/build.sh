#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# build.sh - build or rebuild the images of this repo: the test images of tests/Containerfile.
#
# One test image for each OS: localhost/guide_serverharden_test_<os>:latest, with the label
# io.unclejs.repo=guide_serverharden. The base images are the pinned tags in scripts/common.sh.
# Podman pulls a base image only if it is missing. After the build, the script removes the
# dangling images that have the label of this repo. This script does not run a test.
# Note: tests/test-content.sh builds its images again and removes them at the end (not with --keep).
# Exit code: 0 = all builds passed, 1 = a build failed, 2 = incorrect usage.
#
# Usage: ./scripts/build.sh [<os> ...] [-h|--help]
#   <os>   Build only the images of these OS: rocky10 rhel10 alma9 alma10 ubuntu2404 ubuntu2604
#          fedora44 fedora45. Default: all eight.

set -euo pipefail
WANTED=()
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    -*) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
    *) WANTED+=("$arg") ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

if ((${#WANTED[@]} > 0)); then
  if ! bad="$(valid_os_names "${WANTED[@]}")"; then
    echo "Unknown OS name: ${bad}. Names: ${OS_NAMES[*]} (use --help)" >&2
    exit 2
  fi
else
  WANTED=("${OS_NAMES[@]}")
fi
require_podman

failed=()
for os in "${WANTED[@]}"; do
  log "Build $(test_image "$os") from $(os_base_image "$os")"
  build_test_image "$os" || { warn "The build of $(test_image "$os") failed."; failed+=("$os"); }
done
prune_dangling
((${#failed[@]} == 0)) || die "The build failed for: ${failed[*]}. Read the output above."
log "Build complete: $(for os in "${WANTED[@]}"; do printf '%s ' "$(test_image "$os")"; done)"
