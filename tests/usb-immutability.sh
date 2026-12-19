#!/usr/bin/env bash
# Faraday Sparrow — host-side USB immutability test (plan layer 6B).
#
# Takes a byte-level baseline of a signer stick, then compares after a full
# boot / import / sign / shutdown cycle. Any difference is a finding: the stick
# is supposed to be installation media, not storage.
#
# Usage (root required to read the block device):
#   sudo ./tests/usb-immutability.sh baseline /dev/sdX
#   ...flash once, boot, run the session, power off normally, unplug...
#   sudo ./tests/usb-immutability.sh verify   /dev/sdX
#
# Exit status: 0 identical, 1 changed or usage error.
#
# Notes:
#   * run `baseline` immediately after writing the ISO and running `sync`
#   * this hashes the WHOLE device, including the ISO 9660 image, the EFI
#     system partition and the GPT, so it also catches firmware or filesystem
#     writes that would otherwise be invisible
#   * a difference does not by itself prove the session wrote secrets, but it
#     does disprove "the stick is read-only"; treat it as a release blocker
#   * it cannot detect writes that were reverted byte-for-byte
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
state_dir="$root/.usb-baseline"

die() { echo "usb-immutability: $*" >&2; exit 1; }
note() { echo "usb-immutability: $*"; }

mode=${1:-}
dev=${2:-}

case "$mode" in
  baseline | verify) ;;
  *) die "usage: $0 {baseline|verify} /dev/sdX" ;;
esac
[ -n "$dev" ] || die "usage: $0 {baseline|verify} /dev/sdX"
[ -b "$dev" ] || die "$dev is not a block device"
[ "$(id -u)" -eq 0 ] || die "run as root (needed to read the block device)"

dev=$(readlink -f "$dev")
name=$(basename "$dev")

# Refuse partitions: a whole-disk baseline is the point.
if [ -e "/sys/class/block/$name/partition" ]; then
  die "$dev is a partition; pass the whole disk (e.g. /dev/sda, not /dev/sda1)"
fi

if grep -q "^${dev}[0-9]" /proc/mounts || grep -q "^${dev} " /proc/mounts; then
  die "$dev has mounted partitions; unmount it first"
fi

size=$(blockdev --getsize64 "$dev")
serial=$(cat "/sys/block/$name/device/serial" 2>/dev/null || echo unknown)
manifest="$state_dir/${name}-${serial//\//_}.txt"

fingerprint() {
  note "hashing $dev ($((size / 1024 / 1024)) MiB) — this reads the whole device" >&2
  sha256sum_of_device=$(dd if="$dev" bs=8M iflag=direct status=none | sha256sum | cut -d' ' -f1)
  gpt=$(sfdisk --dump "$dev" 2>/dev/null | sha256sum | cut -d' ' -f1 || echo none)
  blkid_out=$(blkid "$dev" 2>/dev/null | sha256sum | cut -d' ' -f1 || echo none)
  printf 'device_size=%s\ndevice_sha256=%s\nsfdisk_sha256=%s\nblkid_sha256=%s\n' \
    "$size" "$sha256sum_of_device" "$gpt" "$blkid_out"
}

case "$mode" in
  baseline)
    mkdir -p "$state_dir"
    {
      echo "# Faraday Sparrow USB baseline"
      echo "# device: $dev"
      echo "# serial: $serial"
      echo "# taken:  $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      fingerprint
    } >"$manifest"
    note "baseline written to $manifest"
    note "boot the stick, complete a signing session with a TEST SEED, power off"
    note "fully, then re-run: $0 verify $dev"
    ;;

  verify)
    [ -r "$manifest" ] || die "no baseline for $dev (expected $manifest); run 'baseline' first"
    current=$(mktemp)
    fingerprint >"$current"
    if diff -u <(grep -v '^#' "$manifest") "$current" >/tmp/usb-immutability.diff; then
      note "PASS — the stick is byte-identical to its baseline"
      rm -f "$current"
      exit 0
    fi
    echo "--- differences" >&2
    cat /tmp/usb-immutability.diff >&2
    rm -f "$current"
    echo >&2
    note "FAIL — the signer modified the boot medium"
    note "record this as a release blocker; then narrow the cause:"
    note "  * was the ISO flashed exactly once, with 'sync' before the baseline?"
    note "  * did the boot firmware write to the stick (check the changed region)?"
    note "  * is any partition of the stick mounted read-write in the session?"
    exit 1
    ;;
esac
