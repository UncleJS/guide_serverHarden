#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# uninstall.sh - remove what this repo made in Podman on this development computer.
#
# Default:
#   - reset failed systemd user units with the name guide_serverharden* (this repo has no units);
#   - remove the containers (label io.unclejs.repo=guide_serverharden, or the name
#     guide_serverharden_test_<os>), the pods with the label or the prefix guide_serverharden_;
#   - remove the images that this repo built (the test images, the lint image, all images
#     with the label) and the dangling images with the label. Only filtered removal:
#     the script never removes images of other projects;
#   - remove the pulled images in PULLED_IMAGES (scripts/common.sh), if no container and
#     no Quadlet unit uses them. The script tells each image that it keeps, and why;
#   - remove the networks and the secrets with the label or the prefix guide_serverharden_ (this repo makes none).
# The scripts of this repo write no file under $HOME, except the Podman storage.
# The builds use --layers=false, so no layer cache stays.
# Flags (you can use the two together):
#   --purge            Also remove the volumes. This repo makes no volumes.
#   --remove-quadlets  Also remove the units guide_serverharden* from ~/.config/containers/systemd/
#                      and run daemon-reload. This repo has no Quadlet units.
# At the end the script looks for leftovers (containers, pods, images, volumes, networks,
# secrets, units) with the label or the names of this repo. It looks for volumes only with
# --purge, and for units only with --remove-quadlets.
# Exit code: 0 = no leftovers, 1 = leftovers found (the script prints them), 2 = incorrect usage.
#
# Usage: ./scripts/uninstall.sh [--purge] [--remove-quadlets] [-h|--help]

set -euo pipefail
PURGE=no
REMOVE_QUADLETS=no
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    --purge) PURGE=yes ;;
    --remove-quadlets) REMOVE_QUADLETS=yes ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"
require_podman

log "Uninstall guide_serverharden (purge=${PURGE}, remove-quadlets=${REMOVE_QUADLETS})"
OWN_IMAGES="$(for os in "${OS_NAMES[@]}"; do test_image "$os"; done; echo "$LINT_IMAGE")"
OWN_CONTAINERS="$(for os in "${OS_NAMES[@]}"; do test_container "$os"; done)"

# own_names <podman list command ...>: the names in the output that start with NAME_PREFIX.
own_names() { "$@" 2>/dev/null | grep -E "^${NAME_PREFIX}" || true; }
# exact <list>: keep the lines of stdin that are in the list.
exact() { grep -xF -f <(printf '%s\n' "$1") || true; }
# try_rm <kind> <name> <command ...>: run the remove command and tell the result.
# An error does not stop the script. Step 9 reports what remains.
try_rm() {
  local kind="$1" name="$2"
  shift 2
  if "$@" >/dev/null 2>&1; then log "Removed ${kind} ${name}"; else warn "Podman cannot remove the ${kind} ${name}."; fi
}

# 1. systemd user units. This repo has no units. reset-failed removes the failed state of
# a unit with the name of this repo, if one exists.
systemctl --user reset-failed "${NAME_PREFIX}*" 2>/dev/null || true

# 2. Containers and pods. A podman error does not stop the script. Step 9 reports what remains.
{
  podman ps -a --filter "label=${REPO_LABEL}" --format '{{.Names}}' 2>/dev/null || true
  podman ps -a --format '{{.Names}}' 2>/dev/null | exact "$OWN_CONTAINERS"
} | sort -u | while IFS= read -r c; do
  [[ -n "$c" ]] || continue
  try_rm container "$c" podman rm -f --ignore "$c"
done
{
  podman pod ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true
  own_names podman pod ls --format '{{.Name}}'
} | sort -u | while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  try_rm pod "$p" podman pod rm -f --ignore "$p"
done

# 3. Images that this repo built: the exact names, then all images with the label
# (also images without a name), then the dangling images with the label.
for img in $OWN_IMAGES; do
  podman image exists "$img" || continue
  try_rm image "$img" podman rmi -f "$img"
done
{ podman images -a -q --filter "label=${REPO_LABEL}" 2>/dev/null || true; } | sort -u | while IFS= read -r id; do
  [[ -n "$id" ]] || continue
  try_rm image "$id" podman rmi -f "$id"
done
prune_dangling

# 4. Pulled images, only if nothing else uses them. "Uses" is: a container (running or
# stopped) of any project, or a Quadlet unit in UNIT_DIR that names the image.
image_users() {  # image_users <image>: the names of the containers and units that use it
  local f
  podman ps -a --filter "ancestor=$1" --format '{{.Names}}' 2>/dev/null || true
  for f in "$UNIT_DIR"/*.container "$UNIT_DIR"/*.image "$UNIT_DIR"/*.build; do
    [[ -f "$f" ]] || continue
    grep -qE "^[[:space:]]*Image[[:space:]]*=[[:space:]]*${1//./\\.}[[:space:]]*$" "$f" && basename "$f"
  done
  return 0
}
LEFT_IMAGES=""
for img in $PULLED_IMAGES; do
  podman image exists "$img" || continue
  users="$(image_users "$img" | sort -u | tr '\n' ' ')"
  if [[ -n "$users" ]]; then
    log "KEPT image ${img}: in use by ${users}"
  elif rmi_error="$(podman rmi "$img" 2>&1 >/dev/null)"; then
    log "Removed image ${img}"
  elif grep -qiE 'child|in use' <<<"$rmi_error"; then
    # An image of a different project uses this image as its base.
    log "KEPT image ${img}: a different image uses it. Podman message: ${rmi_error##*$'\n'}"
  else
    log "KEPT image ${img}: Podman cannot remove it now. Podman message: ${rmi_error##*$'\n'}"
    LEFT_IMAGES+="${img}"$'\n'
  fi
done

# 5. Networks and secrets. This repo makes none. The script removes them if they exist.
{
  podman network ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true
  own_names podman network ls --format '{{.Name}}'
} | sort -u | while IFS= read -r n; do
  [[ -n "$n" ]] || continue
  try_rm network "$n" podman network rm -f "$n"
done
own_names podman secret ls --format '{{.Name}}' | while IFS= read -r s; do
  try_rm secret "$s" podman secret rm "$s"
done
log "This repo makes no networks and no secrets."

# 6. Files under $HOME.
log "The scripts of this repo write no file under \$HOME (except the Podman storage). Nothing to remove."

# 7. Volumes (only with --purge).
if [[ "$PURGE" == yes ]]; then
  {
    podman volume ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true
    own_names podman volume ls --format '{{.Name}}'
  } | sort -u | while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    try_rm volume "$v" podman volume rm -f "$v"
  done
  log "This repo makes no volumes (--purge)."
else
  log "KEPT volumes: none (this repo makes no volumes; --purge removes volumes)."
fi

# 8. Quadlet units (only with --remove-quadlets).
own_units() { find "$UNIT_DIR" -maxdepth 1 -name "${NAME_PREFIX}*" -printf '%f\n' 2>/dev/null || true; }
if [[ "$REMOVE_QUADLETS" == yes ]]; then
  for u in $(own_units); do rm -f "${UNIT_DIR:?}/${u}" && log "Removed unit ${UNIT_DIR}/${u}"; done
  systemctl --user daemon-reload || warn "systemctl --user daemon-reload failed."
  log "This repo has no Quadlet units (--remove-quadlets). daemon-reload is complete."
else
  log "KEPT Quadlet units: none (this repo has no Quadlet units; --remove-quadlets removes units)."
fi

# 9. Look for leftovers.
LEFT=""
add() { [[ -z "$2" ]] || LEFT+="$1: $(echo "$2" | sort -u | tr '\n' ' ')"$'\n'; }
add containers "$(podman ps -a --filter "label=${REPO_LABEL}" --format '{{.Names}}' 2>/dev/null || true)"
add containers "$(own_names podman ps -a --format '{{.Names}}')"
add pods       "$(podman pod ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true)"
add pods       "$(own_names podman pod ls --format '{{.Name}}')"
add images     "$(podman images -a --filter "label=${REPO_LABEL}" --format '{{.ID}} {{.Repository}}:{{.Tag}}' 2>/dev/null || true)"
add images     "$(podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -F "$IMAGE_PREFIX" || true)"
add images     "$LEFT_IMAGES"
[[ "$PURGE" == no ]] || add volumes "$(podman volume ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true)"
[[ "$PURGE" == no ]] || add volumes "$(own_names podman volume ls --format '{{.Name}}')"
add networks   "$(podman network ls --filter "label=${REPO_LABEL}" --format '{{.Name}}' 2>/dev/null || true)"
add networks   "$(own_names podman network ls --format '{{.Name}}')"
add secrets    "$(own_names podman secret ls --format '{{.Name}}')"
[[ "$REMOVE_QUADLETS" == no ]] || add units "$(own_units)"

if [[ -n "$LEFT" ]]; then
  printf '%s' "$LEFT" >&2
  die "Leftovers found for guide_serverharden. Examine the list above."
fi
log "No leftovers for guide_serverharden."
