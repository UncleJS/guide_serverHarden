#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# common.sh - shared names and functions of the developer scripts (scripts/ and tests/).
#
# Do not run this file. The scripts in scripts/ and tests/test-content.sh source it.
# These scripts are for a development computer with rootless Podman. They do not
# operate on a VPS. The scripts for the VPS are in server/.
# All names that this repo makes in Podman are here: the label, the image names,
# the container names and the pinned image tags.
#
# Usage: source "$(dirname "$0")/common.sh"
# shellcheck disable=SC2034  # The scripts that source this file use the values.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  sed -n '4,/^$/{/^# shellcheck/d;s/^# \{0,1\}//;p}' "$0"
  case "${1:-}" in -h|--help) exit 0 ;; *) exit 2 ;; esac
fi

# ---------------------------------------------------------------- paths
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UNIT_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/containers/systemd"

# ---------------------------------------------------------------- names
# Each image and each container that this repo makes has this label.
REPO_LABEL_KEY=io.unclejs.repo
REPO_LABEL_VALUE=guide_serverharden
REPO_LABEL="${REPO_LABEL_KEY}=${REPO_LABEL_VALUE}"
# Name prefixes. The names of the images and containers of this repo start with these.
IMAGE_PREFIX=localhost/guide_serverharden_
CONTAINER_PREFIX=guide_serverharden_
NAME_PREFIX=guide_serverharden_   # pods, volumes, networks, secrets, units (this repo makes none)

# ---------------------------------------------------------------- pinned images
IMAGE_SHELLCHECK=docker.io/koalaman/shellcheck-alpine:v0.11.0
IMAGE_MARKDOWNLINT=docker.io/davidanson/markdownlint-cli2:v0.24.0
IMAGE_OS_ALMA9=docker.io/library/almalinux:9.8
IMAGE_OS_ALMA10=docker.io/library/almalinux:10.2
# Main targets: Rocky Linux 10 and RHEL 10. RHEL 10 is tested with the free UBI 10 image
# (no subscription, a subset of the RHEL repositories).
IMAGE_OS_ROCKY10=quay.io/rockylinux/rockylinux:10.3
IMAGE_OS_RHEL10=registry.access.redhat.com/ubi10/ubi:10.3
IMAGE_OS_UBUNTU2404=docker.io/library/ubuntu:24.04
IMAGE_OS_UBUNTU2604=docker.io/library/ubuntu:26.04
IMAGE_OS_FEDORA44=docker.io/library/fedora:44
IMAGE_OS_FEDORA45=docker.io/library/fedora:45
# Third-party images that the scripts pull. scripts/uninstall.sh removes them if no container uses them.
PULLED_IMAGES="${IMAGE_SHELLCHECK} ${IMAGE_MARKDOWNLINT} ${IMAGE_OS_ALMA9} ${IMAGE_OS_ALMA10} ${IMAGE_OS_ROCKY10} ${IMAGE_OS_RHEL10} ${IMAGE_OS_UBUNTU2404} ${IMAGE_OS_UBUNTU2604} ${IMAGE_OS_FEDORA44} ${IMAGE_OS_FEDORA45}"

# The lint image (scripts/lint.sh removes it after the run).
LINT_IMAGE="${IMAGE_PREFIX}lint:latest"

# ---------------------------------------------------------------- test OS
# OS names of tests/test-content.sh and scripts/build.sh.
OS_NAMES=(rocky10 rhel10 alma9 alma10 ubuntu2404 ubuntu2604 fedora44 fedora45)

# os_base_image <os>: the pinned base image of the OS.
os_base_image() {
  case "$1" in
    alma9)      echo "$IMAGE_OS_ALMA9" ;;
    alma10)     echo "$IMAGE_OS_ALMA10" ;;
    rocky10)    echo "$IMAGE_OS_ROCKY10" ;;
    rhel10)     echo "$IMAGE_OS_RHEL10" ;;
    ubuntu2404) echo "$IMAGE_OS_UBUNTU2404" ;;
    ubuntu2604) echo "$IMAGE_OS_UBUNTU2604" ;;
    fedora44)   echo "$IMAGE_OS_FEDORA44" ;;
    fedora45)   echo "$IMAGE_OS_FEDORA45" ;;
    *) return 1 ;;
  esac
}
# os_has_cis <os>: true if the guide has a CIS Level 1 Server profile for the OS.
os_has_cis() { [[ "$1" != ubuntu2604 && "$1" != fedora* ]]; }
# os_family <os>: rhel or ubuntu (the name of the tailoring files).
os_family() { case "$1" in alma*|rocky*|rhel*|fedora*) echo rhel ;; *) echo ubuntu ;; esac; }
test_image()     { echo "${IMAGE_PREFIX}test_$1:latest"; }
test_container() { echo "${CONTAINER_PREFIX}test_$1"; }

# valid_os_names <name> ...: true if each name is in OS_NAMES. Prints the first bad name.
valid_os_names() {
  local n
  for n in "$@"; do
    printf '%s\n' "${OS_NAMES[@]}" | grep -qxF -- "$n" || { echo "$n"; return 1; }
  done
}

# ---------------------------------------------------------------- output
utc_now() { date -u '+%Y-%m-%d %H:%M:%S'; }
log()  { printf '%s UTC %s\n' "$(utc_now)" "$*"; }
warn() { printf '%s UTC WARNING: %s\n' "$(utc_now)" "$*" >&2; }
die()  { printf '%s UTC ERROR: %s\n' "$(utc_now)" "$*" >&2; exit 1; }

# help_text <script>: print the comment block at the top of a script (from line 4).
help_text() { sed -n '4,/^$/{/^# shellcheck/d;s/^# \{0,1\}//;p}' "$1"; }

# ---------------------------------------------------------------- user session
# A shell from "su" or a plain SSH command can be without these variables.
# systemctl --user and rootless Podman use them. Set them if the paths exist.
ensure_user_session() {
  local dir
  dir="/run/user/$(id -u)"
  if [[ -z "${XDG_RUNTIME_DIR:-}" && -d "$dir" ]]; then export XDG_RUNTIME_DIR="$dir"; fi
  if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" && -n "${XDG_RUNTIME_DIR:-}" && -S "${XDG_RUNTIME_DIR}/bus" ]]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
  fi
}
ensure_user_session

# require_podman: stop if podman is missing, if the user is root, or if Podman is not rootless.
require_podman() {
  command -v podman >/dev/null 2>&1 || die "podman is not installed. Install rootless Podman, then run the script again."
  [[ "$(id -u)" -ne 0 ]] || die "Do not run this script as root. Run it as a normal user with rootless Podman."
  [[ "$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null || true)" == true ]] \
    || die "Podman is not rootless for this user. Examine 'podman info'."
}

# ---------------------------------------------------------------- build
# build_test_image <os>: build the test image of the OS from tests/Containerfile.
# The build context is the repo root. The source is copied in (no bind mount).
# --layers=false: the build keeps no intermediate images and no layer cache.
# The build output goes to stdout. The return code is the code of podman build.
build_test_image() {
  local os="$1" base
  base="$(os_base_image "$os")" || die "Unknown OS name: ${os}."
  podman build --layers=false --pull=missing \
    --label "$REPO_LABEL" --label "${REPO_LABEL_KEY}.os=${os}" \
    --build-arg "BASE_IMAGE=${base}" \
    -t "$(test_image "$os")" -f "${REPO_ROOT}/tests/Containerfile" "$REPO_ROOT"
}

# prune_dangling: remove the dangling images of this repo (only images with the label).
prune_dangling() {
  podman image prune -f --filter "label=${REPO_LABEL}" >/dev/null 2>&1 || true
}
