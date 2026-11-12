#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
# in-container.sh - the test that runs in a test container (tests/Containerfile).
#
# Do not run this script on a host. tests/test-content.sh builds the image and runs
# this script as root in a container. The script stops if it is not in a container.
# Steps (one result line for each step):
#   immediate  server/immediate.sh in report mode. Exit code 0 or 1, step lines,
#              no bash error, no change in /etc.
#   tailor     server/scan.sh --tailor-only. Exit code 0, tailoring.xml is written, no ERROR.
#   scan       server/scan.sh. Exit code 0 or 3, the HTML report and the ARF results are written.
#   remediate  server/remediate.sh without --apply. Exit code 0, a fix script is written,
#              no change in /etc.
# With --no-cis (an OS without a CIS profile, for example Ubuntu 26.04): the step tailor
# is not done. scan.sh and remediate.sh must stop with exit code 1 and the message "No CIS profile".
# Output: the output of the server scripts, and these lines:
#   TEST <step> PASS|FAIL <text>    the result of a step
#   SKIPID rule|variable <id>       an ID of tailoring/ that scan.sh skipped (not in the datastream)
#   TEST_END                        the last line
#
# Usage: tests/in-container.sh [--no-cis] [-h|--help]

set -uo pipefail
CIS=yes
for arg in "$@"; do
  case "$arg" in
    -h|--help) sed -n '4,/^$/{s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    --no-cis) CIS=no ;;
    *) echo "Unknown option: $arg (use --help)" >&2; exit 2 ;;
  esac
done
[[ -f /run/.containerenv || "${container:-}" == oci || "${container:-}" == podman ]] \
  || { echo "ERROR: this script runs in a test container only. Use tests/test-content.sh." >&2; exit 1; }
[[ "$(id -u)" -eq 0 ]] || { echo "ERROR: this script runs as root in the test container." >&2; exit 1; }

GUIDE="$(cd "$(dirname "$0")/.." && pwd)"
HARDEN_DIR="${HARDEN_DIR:-/root/hardening}"
export HARDEN_DIR
STEP_TIMEOUT=3600   # seconds for one server script
WORK="$(mktemp -d)"
OUT="${WORK}/out"

result() { echo "TEST $1 $2 $3"; }   # result <step> PASS|FAIL <text>

# etc_state: a list of all files, directories and links in /etc with mode, owner and
# SHA-256. Two lists that are not equal show a change.
etc_state() {
  find /etc -xdev \( -type f -o -type d -o -type l \) -printf '%y %m %U:%G %p %l\n' 2>/dev/null | sort
  find /etc -xdev -type f -print0 2>/dev/null | sort -z | xargs -0 -r sha256sum 2>/dev/null
}

# run_script <name> <args> ...: run server/<name> with a time limit, without input.
# The output goes to the screen and to OUT. Sets RC.
run_script() {
  local name="$1" path="${GUIDE}/server/$1"
  shift
  RC=0
  : > "$OUT"
  if [[ ! -f "$path" ]]; then
    echo "server/${name} is missing." | tee "$OUT"
    RC=127
    return
  fi
  echo "---- $(date -u '+%Y-%m-%d %H:%M:%S') UTC run: server/${name} $*"
  # bash runs the script, so a missing execute bit does not stop the other checks.
  # problems() reports a missing execute bit.
  timeout "$STEP_TIMEOUT" bash "$path" "$@" </dev/null 2>&1 | tee "$OUT"
  RC="${PIPESTATUS[0]}"
  echo "---- exit code ${RC}"
}

# problems <name>: print the problems that apply to each step. No output = no problem.
problems() {
  if [[ ! -f "${GUIDE}/server/$1" ]]; then
    echo "server/$1 is missing."
  elif [[ ! -x "${GUIDE}/server/$1" ]]; then
    echo "server/$1 is not executable."
  fi
  ((RC != 124)) || echo "server/$1 did not stop in ${STEP_TIMEOUT} s."
  if grep -qE '(: line [0-9]+: |unbound variable|syntax error|command not found)' "$OUT"; then
    echo "server/$1 printed a bash error: $(grep -m 1 -E '(: line [0-9]+: |unbound variable|syntax error|command not found)' "$OUT")"
  fi
}

# finish <step> <problem lines>: print the result line of the step.
finish() {
  local step="$1" text="$2"
  if [[ -z "$text" ]]; then
    result "$step" PASS "${3:-exit code ${RC}}"
  else
    result "$step" FAIL "$(echo "$text" | tr '\n' ' ' | sed 's/ *$//')"
  fi
}

# etc_diff <before>: print the first changed lines of /etc.
etc_diff() {
  etc_state > "${WORK}/etc.after"
  if ! command -v diff >/dev/null 2>&1; then echo "The test image has no diff. The script cannot compare /etc."; return 0; fi
  diff "$1" "${WORK}/etc.after" | grep -E '^[<>]' | head -n 10 || true
}

# ---------------------------------------------------------------- immediate
etc_state > "${WORK}/etc.before"
run_script immediate.sh
p="$(problems immediate.sh)"
if ((RC != 0 && RC != 1)); then p+=$'\n'"Exit code ${RC} (0 or 1 is correct)."; fi
n="$(grep -cE '^(PASS|WARN|FAIL|INFO)  step [0-9]+: ' "$OUT" || true)"
((n > 0)) || p+=$'\n'"No step line (PASS|WARN|FAIL|INFO  step <n>: <text>)."
d="$(etc_diff "${WORK}/etc.before")"
if [[ -n "$d" ]]; then
  echo "Changes in /etc:"; echo "$d"
  p+=$'\n'"Report mode changed /etc (see the lines above)."
fi
finish immediate "$(sed '/^$/d' <<<"$p")" "exit code ${RC}, ${n} step lines, no change in /etc"

if [[ "$CIS" == yes ]]; then
  # -------------------------------------------------------------- tailor
  run_script scan.sh --tailor-only
  p="$(problems scan.sh)"
  ((RC == 0)) || p+=$'\n'"Exit code ${RC} (0 is correct)."
  [[ -s "${HARDEN_DIR}/tailoring.xml" ]] || p+=$'\n'"${HARDEN_DIR}/tailoring.xml is missing or empty."
  if grep -q 'ERROR' "$OUT"; then p+=$'\n'"The output has an error: $(grep -m 1 'ERROR' "$OUT")"; fi
  sed -n 's/.*SKIP \(rule\|variable\) \([^:[:space:]]*\):.*/SKIPID \1 \2/p' "$OUT"
  skipped="$(grep -c 'SKIP \(rule\|variable\) ' "$OUT" || true)"
  finish tailor "$(sed '/^$/d' <<<"$p")" "exit code ${RC}, tailoring.xml written, ${skipped} IDs skipped"

  # -------------------------------------------------------------- scan
  run_script scan.sh
  p="$(problems scan.sh)"
  if ((RC != 0 && RC != 3)); then p+=$'\n'"Exit code ${RC} (0 or 3 is correct)."; fi
  html="$(find "$HARDEN_DIR" -maxdepth 1 -name 'cis-l1_*.html' -size +0 2>/dev/null | sort | tail -n 1)"
  arf="$(find "$HARDEN_DIR" -maxdepth 1 -name 'cis-l1_*.arf.xml' -size +0 2>/dev/null | sort | tail -n 1)"
  [[ -n "$html" ]] || p+=$'\n'"No HTML report ${HARDEN_DIR}/cis-l1_<stamp>.html."
  [[ -n "$arf" ]] || p+=$'\n'"No ARF results ${HARDEN_DIR}/cis-l1_<stamp>.arf.xml."
  finish scan "$(sed '/^$/d' <<<"$p")" "exit code ${RC}, wrote $(basename "${html:-none}") and $(basename "${arf:-none}")"

  # -------------------------------------------------------------- remediate
  etc_state > "${WORK}/etc.before"
  run_script remediate.sh
  p="$(problems remediate.sh)"
  ((RC == 0)) || p+=$'\n'"Exit code ${RC} (0 is correct)."
  fix="$(find "$HARDEN_DIR" -maxdepth 1 -name 'fix_*.sh' -size +0 2>/dev/null | sort | tail -n 1)"
  [[ -n "$fix" ]] || p+=$'\n'"No fix script ${HARDEN_DIR}/fix_<stamp>.sh."
  if compgen -G "${HARDEN_DIR}/fix_*.log" >/dev/null; then p+=$'\n'"A fix log exists: the fix script ran."; fi
  d="$(etc_diff "${WORK}/etc.before")"
  if [[ -n "$d" ]]; then
    echo "Changes in /etc:"; echo "$d"
    p+=$'\n'"remediate.sh without --apply changed /etc (see the lines above)."
  fi
  finish remediate "$(sed '/^$/d' <<<"$p")" "exit code ${RC}, wrote $(basename "${fix:-none}"), no change in /etc"
else
  # -------------------------------------------------------------- no CIS profile
  for s in scan remediate; do
    run_script "${s}.sh"
    p="$(problems "${s}.sh")"
    ((RC == 1)) || p+=$'\n'"Exit code ${RC} (1 is correct: no CIS profile for this OS)."
    grep -qi 'no CIS profile' "$OUT" || p+=$'\n'"The message 'No CIS profile' is missing."
    finish "$s" "$(sed '/^$/d' <<<"$p")" "exit code ${RC}, message 'No CIS profile'"
  done
fi

rm -rf "$WORK"
echo TEST_END
