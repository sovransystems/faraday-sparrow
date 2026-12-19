#!/usr/bin/env bash
# Faraday Sparrow — release-check harness (host side).
#
# One command that produces one evidence file: it builds the ISO, hashes it,
# runs the configuration/artifact/hardening/static checks and writes a markdown
# record under tests/results/. That file is what gets quoted in
# SECURITY_AUDIT.md, so nothing has to be remembered by hand.
#
# Usage:
#   ./tests/run-release-checks.sh [nixosConfiguration]   # default: faraday-prod
#
# The harness writes exactly three things: the evidence file under tests/results/,
# on a fully passing run faraday-iso.sha256, and the ./result symlink (pointed at
# the ISO directory so `dd if=result/iso/*.iso` cannot pick up a stale image).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root" || exit 2

cfg=${1:-faraday-prod}
mkdir -p tests/results

ts=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
rev=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)
dirty=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
host=$(uname -srm)

echo "== Faraday Sparrow release checks: $cfg"
echo "   branch $branch @ $rev (dirty files: $dirty)"
echo

n_fail=0
declare -a table=()
declare -a logs=()

run_check() {
  local name=$1
  shift
  local out status
  echo "== $name"
  if out=$("$@" 2>&1); then
    status=PASS
  else
    status=FAIL
    n_fail=$((n_fail + 1))
  fi
  printf '%s\n' "$out" | sed 's/^/   /'
  table+=("| $name | $status |")
  logs+=("### $name — $status" "" '```text' "$out" '```' "")
  echo
}

# --- 1. build -------------------------------------------------------------
echo "== build .#nixosConfigurations.${cfg}.config.system.build.isoImage"
iso_attr=".#nixosConfigurations.${cfg}.config.system.build.isoImage"
build_log=$(mktemp)
build_out=$(mktemp)
# Read the output path from nix rather than from ./result: ./result is a shared,
# overwritable symlink, and the check scripts used to point it at a kernel config
# file. A stale ./result is worse than a missing one, because it flashes an
# older image without complaining.
# stdout carries the output path (and nothing else); stderr carries the build
# log. Keeping them apart means the path is not "the last line of a log".
if nix build -L --show-trace --print-out-paths "$iso_attr" >"$build_out" 2>"$build_log"; then
  iso_dir=$(tail -n1 "$build_out")
  # Build logs go to the console during the run but only the tail is kept in the
  # evidence file: a cold kernel build is tens of thousands of lines, and an
  # unreadable evidence file is not evidence.
  tail -n 40 "$build_log" | sed 's/^/   /'
  echo "   (full log: keep the terminal output or re-run with tee; last 40 lines above)"
  logs+=("### nix build — output" "" '```text' "$(tail -n 40 "$build_log")" '```' "")
  table+=("| nix build | PASS |")
else
  iso_dir=""
  tail -n 80 "$build_log" | sed 's/^/   /' >&2
  table+=("| nix build | FAIL |")
  logs+=("### nix build — output" "" '```text' "$(tail -n 80 "$build_log")" '```' "")
  echo "== build failed; the checks below would test a previous image" >&2
  n_fail=$((n_fail + 1))
fi

iso=""
[ -n "${iso_dir:-}" ] && iso=$(ls "$iso_dir"/iso/*.iso 2>/dev/null | head -n1 || true)

iso=$(ls result/iso/*.iso 2>/dev/null | head -n1 || true)
if [ -n "$iso" ]; then
  sha=$(sha256sum "$iso" | cut -d' ' -f1)
  size=$(du -h "$iso" | cut -f1)
  iso_name=$(basename "$iso")
else
  sha=""; size=""; iso_name="(no ISO produced)"
fi

# --- 2. checks ------------------------------------------------------------
# The artifact check inspects the kernel module tree and deliberately never
# builds it: on a configuration that has not been built before, that tree is not
# in the store even when the ISO is, and the check then reports the tree as
# absent. Realise it here and pass the path, so 'PASS' always means 'inspected'
# rather than 'was already lying around'.
mod_tree=$(nix build --no-link --print-out-paths \
  ".#nixosConfigurations.${cfg}.config.boot.kernelPackages.kernel.modules" 2>/dev/null | tail -n1 || true)
if [ -n "$mod_tree" ]; then
  echo "== kernel module tree: $mod_tree"
else
  echo "== warning: could not realise the kernel module tree for $cfg" >&2
fi

run_check "check-kernel-config" ./scripts/check-kernel-config "$cfg"
if [ -n "$mod_tree" ]; then
  run_check "check-kernel-artifacts" ./scripts/check-kernel-artifacts "$mod_tree"
else
  run_check "check-kernel-artifacts" ./scripts/check-kernel-artifacts "$cfg"
fi
run_check "check-kernel-hardening" ./scripts/check-kernel-hardening "$cfg"
run_check "static-checks" ./tests/static-checks.sh "$cfg"

# --- 3. evidence file -----------------------------------------------------
out="tests/results/${ts%%T*}-${cfg}-${sha:0:12}${sha:+}.md"
[ -n "$sha" ] || out="tests/results/${ts%%T*}-${cfg}-build-failed.md"

{
  echo "# Release check — $cfg"
  echo
  echo "| Field | Value |"
  echo "|---|---|"
  echo "| Timestamp (UTC) | $ts |"
  echo "| Branch | $branch |"
  echo "| Commit | $rev |"
  echo "| Uncommitted files | $dirty |"
  echo "| Host | $host |"
  echo "| Configuration | $cfg |"
  echo "| ISO | $iso_name |"
  echo "| ISO size | $size |"
  echo "| ISO SHA-256 | \`$sha\` |"
  echo
  echo "## Checks"
  echo
  echo "| Check | Result |"
  echo "|---|---|"
  printf '%s\n' "${table[@]}"
  echo
  echo "## Output"
  echo
  printf '%s\n' "${logs[@]}"
  echo "## Still unproven by this file"
  echo
  echo "Everything here is host-side and static. It says nothing about runtime"
  echo "behaviour. The remaining gates are, in order:"
  echo
  echo "1. Flash this exact ISO hash and run \`verify-airgap\` → \`FARADAY: SEALED\`."
  echo "2. Run \`faraday-verify-media\` → \`FARADAY: MEDIA-OK\`."
  echo "3. Run test B (USB immutability) — see tests/README.md."
  echo "4. Run test A (stateless reboot), including \`FARADAY: TEARDOWN-COMPLETE\`."
  echo "5. Record the results here and in SECURITY_AUDIT.md."
} >"$out"

echo "== evidence written to $out"

# --- 4. authoritative hash ------------------------------------------------
# faraday-iso.sha256 is what README/SECURITY_AUDIT quote and what gets flashed.
# Rewrite it only when the whole run passed: a failing build must never replace
# a known-good record with an unverified hash.
if [ "$n_fail" -eq 0 ] && [ -n "$sha" ]; then
  {
    echo "# Faraday Sparrow — authoritative release image hash."
    echo "# Written by tests/run-release-checks.sh on a fully passing run."
    echo "# Do not hand-edit: regenerate instead of patching the hex string."
    echo "#"
    echo "# configuration: $cfg"
    echo "# branch: $branch"
    echo "# commit: $rev"
    echo "# date: $ts"
    echo "# size: $size"
    echo "# evidence: $out"
    echo "$sha  $iso_name"
  } >faraday-iso.sha256
  ln -sfn "$iso_dir" result
  echo "== faraday-iso.sha256 rewritten; commit it together with the evidence file"
  echo "== flash with: sudo dd if=$iso of=/dev/sdX bs=4M status=progress conv=fsync"
  if ! grep -q "$sha" README.md 2>/dev/null || ! grep -q "$sha" SECURITY_AUDIT.md 2>/dev/null; then
    echo "== NOTE: README.md and/or SECURITY_AUDIT.md still quote an older hash."
    echo "   Update both to $sha; static-checks will keep failing until they agree."
  fi
fi
if [ "$n_fail" -eq 0 ]; then
  echo "== RESULT: host-side checks passed (runtime gates still open)"
  exit 0
fi
echo "== RESULT: $n_fail check(s) failed" >&2
exit 1
