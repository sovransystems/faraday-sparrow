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
# The harness writes exactly two things: the evidence file under tests/results/
# and, on a fully passing run, faraday-iso.sha256. Nothing else is touched.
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
if nix build -L --show-trace ".#nixosConfigurations.${cfg}.config.system.build.isoImage" 2>&1 | sed 's/^/   /'; then
  table+=("| nix build | PASS |")
else
  table+=("| nix build | FAIL |")
  echo "static-checks: build failed; stopping here" >&2
  n_fail=$((n_fail + 1))
fi

iso=$(ls result/iso/*.iso 2>/dev/null | head -n1 || true)
if [ -n "$iso" ]; then
  sha=$(sha256sum "$iso" | cut -d' ' -f1)
  size=$(du -h "$iso" | cut -f1)
  iso_name=$(basename "$iso")
else
  sha=""; size=""; iso_name="(no ISO produced)"
fi

# --- 2. checks ------------------------------------------------------------
run_check "check-kernel-config" ./scripts/check-kernel-config
run_check "check-kernel-artifacts" ./scripts/check-kernel-artifacts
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
  echo "== faraday-iso.sha256 rewritten; commit it together with the evidence file"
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
